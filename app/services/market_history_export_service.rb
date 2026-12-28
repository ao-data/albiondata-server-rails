require 'open3'
require 'zlib'

# Exports one month of market_history to <export path>/market_history_YYYY_MM.sql.gz, and optionally deletes the
# exported rows afterwards. Rows are only deleted after every value in the archive has been compared with the database.
#
#   MarketHistoryExportService.export('west')                      # the default month, 6 months ago
#   MarketHistoryExportService.export('west', 2026, 6)
#   MarketHistoryExportService.export('west', 2026, 6, true)       # also delete the exported rows
#   MarketHistoryExportService.delete_month('west', 2026, 6)       # delete rows that are already in the archive
#   MarketHistoryExportService.copy_daily_to_monthly('west')       # latest full dump, named for the previous month
#
# Every call is safe to repeat: a finished archive is reused, and an interrupted delete picks up where it stopped.
class MarketHistoryExportService
  class ExportError < StandardError; end
  class AlreadyExistsError < ExportError; end

  SERVERS = %w[west east europe].freeze
  ID_BATCH_SIZE = 1000
  DELETE_PAUSE_SECONDS = 0.05

  # Archives on disk come in several layouts: one row per INSERT, or many rows per INSERT on one line or on a line each.
  INSERT_PATTERN = /\AINSERT +(?:IGNORE +)?INTO `(\w+)` VALUES/n
  ROW_PATTERN = /\(((?:'(?:[^'\\]|\\.)*'|[^()'])*)\)/n
  VALUE_PATTERN = /'((?:[^'\\]|\\.)*)'|([^,']+)/n
  ESCAPES = { '0' => "\0", 'n' => "\n", 'r' => "\r", 'Z' => "\x1A" }.freeze

  class << self
    # Only the scheduled workers check this. Calling the methods below directly always works.
    def scheduled_runs_enabled?
      ENV['MONTHLY_EXPORTS_ENABLED'] == 'true'
    end

    def export(server_id, year = nil, month = nil, delete_data = false)
      first_day = resolve_month(year, month)
      ensure_deletable!(first_day) if delete_data
      file = archive_path(server_id, first_day)
      ensure_directory!(File.dirname(file))

      with_lock(file) do
        rows = write_archive(server_id, first_day, file)
        deleted = delete_data ? delete_archived_rows(server_id, first_day, file) : 0
        { file: file, rows: rows, deleted: deleted }
      end
    end

    # Deletes only rows that are in the month's archive. Returns the number of rows deleted.
    def delete_month(server_id, year, month)
      first_day = resolve_month(year, month)
      ensure_deletable!(first_day)
      file = archive_path(server_id, first_day)
      raise ExportError, "Nothing deleted: #{file} does not exist" unless File.exist?(file)

      with_lock(file) { delete_archived_rows(server_id, first_day, file) }
    end

    # Copies the newest db_backup_<timestamp>.tgz in the export path to monthly_db_backup_YYYY-MM.tgz. The name is for
    # the previous month unless another is given. An existing monthly file is never overwritten.
    def copy_daily_to_monthly(server_id, year = nil, month = nil)
      first_day = resolve_month(year, month, default: Time.now.utc.to_date.prev_month.beginning_of_month)
      dir = setting(server_id, 'EXPORT_PATH')
      # The timestamp in the name sorts in date order.
      daily = Dir.glob('db_backup_*.tgz', base: dir).max
      raise ExportError, "No db_backup_*.tgz file in #{dir}" unless daily

      source = File.join(dir, daily)
      file = File.join(dir, "monthly_db_backup_#{first_day.strftime('%Y-%m')}.tgz")
      with_lock(file) do
        raise AlreadyExistsError, "#{file} already exists" if File.exist?(file)

        partial = hidden_path(file, 'partial')
        begin
          FileUtils.copy_file(source, partial)
          verify_gzip!(partial, source)
          File.open(partial, &:fsync)
          File.rename(partial, file)
        ensure
          FileUtils.rm_f(partial)
        end
      end
      { file: file, source: source }
    end

    def count_month(server_id, year, month)
      count_rows(server_id, resolve_month(year, month))
    end

    # We keep the current month plus 6 full months, and export a month before that so there is time to redo a bad export.
    def default_month
      (Time.now.utc - 6.months).to_date.beginning_of_month
    end

    # Reads the whole file, which also verifies the gzip checksum. Raises Zlib::Error if the file is damaged.
    def count_records(gz_file)
      count = 0
      each_row(gz_file) { count += 1 }
      count
    end

    private

    def resolve_month(year, month, default: default_month)
      return default if year.nil? && month.nil?
      raise ArgumentError, 'Give both year and month, or neither' if year.nil? || month.nil?

      Date.new(Integer(year.to_s, 10), Integer(month.to_s, 10), 1)
    end

    def ensure_deletable!(first_day)
      return if first_day <= default_month

      raise ArgumentError, "Refusing to delete #{first_day.strftime('%Y-%m')}: only #{default_month.strftime('%Y-%m')} and older can be deleted"
    end

    def setting(server_id, name)
      raise ArgumentError, "Unknown server: #{server_id.inspect}" unless SERVERS.include?(server_id)

      key = "MYSQL_#{server_id.upcase}_#{name}"
      ENV[key].presence || raise(ExportError, "#{key} is not set")
    end

    def archive_path(server_id, first_day)
      File.join(setting(server_id, 'EXPORT_PATH'), "market_history_#{first_day.strftime('%Y_%m')}.sql.gz")
    end

    # In production a missing directory means the volume is not mounted, and files written there would be lost with the
    # container.
    def ensure_directory!(dir)
      return if File.directory?(dir)
      raise ExportError, "#{dir} does not exist. Is the export volume mounted in this container?" if Rails.env.production?

      FileUtils.mkdir_p(dir)
    end

    def hidden_path(file, suffix)
      File.join(File.dirname(file), ".#{File.basename(file)}.#{suffix}")
    end

    # The lock is released by the OS if the process dies.
    def with_lock(file)
      File.open(hidden_path(file, 'lock'), File::RDWR | File::CREAT) do |lock|
        raise ExportError, "Another export is already using #{file}" unless lock.flock(File::LOCK_EX | File::LOCK_NB)

        yield
      end
    end

    # Returns the number of records in the archive.
    def write_archive(server_id, first_day, file)
      expected = count_rows(server_id, first_day)
      archived = existing_records(file)
      return archived if archived.positive? && expected.zero?
      return archived if archived.positive? && archived >= expected && compare(server_id, first_day, file)[:same] == expected

      if archived > expected
        raise ExportError, "#{file} has #{archived} records but the database only has #{expected}. " \
                           'Keeping the existing file; move it away first if it really should be replaced'
      end
      raise ExportError, "No #{first_day.strftime('%Y-%m')} rows to export for #{server_id}" if expected.zero?

      partial = hidden_path(file, 'partial')
      begin
        dump(server_id, first_day, partial)
        written = count_records(partial)
        expected = count_rows(server_id, first_day)
        same = compare(server_id, first_day, partial)[:same]
        unless written == expected && same == expected
          raise ExportError, "Export validation failed: the dump has #{written} records and the database has #{expected}, " \
                             "of which #{same} are the same (#{file})"
        end

        File.open(partial, &:fsync)
        set_aside(file)
        File.rename(partial, file)
      ensure
        FileUtils.rm_f(partial)
      end
      written
    end

    def existing_records(file)
      File.exist?(file) ? count_records(file) : 0
    rescue Zlib::Error => e
      Rails.logger.warn("MarketHistoryExportService: #{file} is damaged (#{e.message})")
      0
    end

    # The file may be something other than an earlier export, such as a renamed full dump, so it is never deleted.
    def set_aside(file)
      return unless File.exist?(file)

      backup = "#{file}.replaced-#{Time.now.utc.strftime('%Y%m%d%H%M%S%6N')}"
      File.rename(file, backup)
      Rails.logger.warn("MarketHistoryExportService: moved the previous #{file} to #{backup}")
    end

    def dump(server_id, first_day, target)
      where = "`aggregation` in (#{aggregations(server_id).join(',')}) " \
              "and `timestamp` >= '#{first_day} 00:00:00' and `timestamp` < '#{first_day.next_month} 00:00:00'"
      # --single-transaction reads a consistent snapshot without locking out ingestion.
      # --insert-ignore lets an archive be imported over a full dump that already has some of the same rows.
      mysqldump = [
        { 'MYSQL_PWD' => ENV["MYSQL_#{server_id.upcase}_PASS"].to_s },
        'mysqldump',
        "--host=#{setting(server_id, 'HOST')}",
        "--user=#{setting(server_id, 'USER')}",
        '--single-transaction',
        '--compact',
        '--no-create-info',
        '--insert-ignore',
        "--where=#{where}",
        setting(server_id, 'DB'),
        'market_history'
      ]

      # Newer versions of mysqldump start with a sandbox comment that some older clients cannot import.
      strip_comment = ['sed', '-e', '1{/^\/\*M!999999/d;}']

      Tempfile.create('market_history_export') do |errors|
        statuses = Open3.pipeline(mysqldump, strip_comment, ['gzip', '-c'], out: target, err: [errors.path, 'a'])
        next if statuses.all?(&:success?)

        raise ExportError, "Export failed (#{statuses.join(', ')}): #{File.read(errors.path).strip}"
      end
    end

    # Rows are replaced under a new id rather than updated, so a row written after the export is never deleted.
    def delete_archived_rows(server_id, first_day, file)
      raise ExportError, "Nothing deleted: no market_history rows found in #{file}" if count_records(file).zero?

      different = compare(server_id, first_day, file)[:different]
      if different.positive?
        raise ExportError, "Nothing deleted: #{different} rows in #{file} have different values in the database"
      end

      deleted = 0
      each_batch(server_id, file) do |archived|
        ids = same_ids(archived, database_rows(server_id, first_day, archived.keys))
        next if ids.empty?

        deleted += with_database(server_id) { month_rows(first_day).where(id: ids).delete_all }
        sleep DELETE_PAUSE_SECONDS
      end

      remaining = count_rows(server_id, first_day)
      if remaining.positive?
        Rails.logger.warn("MarketHistoryExportService: kept #{remaining} #{server_id} rows that are not in #{file}")
      end
      deleted
    end

    # Compares every value of the archived rows that are still in the database.
    def compare(server_id, first_day, file)
      result = { same: 0, different: 0 }
      each_batch(server_id, file) do |archived|
        current = database_rows(server_id, first_day, archived.keys)
        same = same_ids(archived, current).size
        result[:same] += same
        result[:different] += current.size - same
      end
      result
    end

    def same_ids(archived, current)
      current.filter_map { |id, values| id if archived[id] == values }
    end

    # Both sides are { id => all column values as strings }, in the column order of the table, which mysqldump also uses.
    def each_batch(server_id, file)
      id_index = column_names(server_id).index('id')
      batch = {}
      each_row(file) do |row|
        values = parse_values(row)
        batch[values[id_index].to_i] = values
        next if batch.size < ID_BATCH_SIZE

        yield batch
        batch = {}
      end
      yield batch if batch.any?
    end

    def database_rows(server_id, first_day, ids)
      columns = column_names(server_id)
      id_index = columns.index('id')
      with_database(server_id) do
        connection = MarketHistory.connection
        select = columns.map { |name| "CAST(#{connection.quote_column_name(name)} AS CHAR)" }.join(', ')
        rows = connection.select_rows(month_rows(first_day).where(id: ids).select(Arel.sql(select)).to_sql)
        rows.to_h { |values| [values[id_index].to_i, values.map { |value| normalize(value.b) }] }
      end
    end

    def parse_values(row)
      row.scan(VALUE_PATTERN).map do |quoted, plain|
        next plain unless quoted

        quoted = quoted.gsub(/\\(.)/mn) { ESCAPES.fetch(Regexp.last_match(1), Regexp.last_match(1)) } if quoted.include?('\\')
        normalize(quoted)
      end
    end

    # The timestamp column had no fraction in some versions of the table.
    def normalize(value)
      value.end_with?('.000000') ? value.delete_suffix('.000000') : value
    end

    # Yields the text between the parentheses of each market_history row.
    def each_row(gz_file)
      table = nil
      each_line(gz_file) do |line|
        insert = INSERT_PATTERN.match(line)
        table = insert[1] if insert
        next unless table == 'market_history'

        line.scan(ROW_PATTERN) { |(row)| yield row }
      end
    end

    def each_line(gz_file, &block)
      Zlib::GzipReader.open(gz_file, external_encoding: Encoding::BINARY) { |gz| gz.each_line(&block) }
    end

    # Reading to the end verifies the checksum, so this catches a daily that is damaged or still being written.
    def verify_gzip!(copy, source)
      Zlib::GzipReader.open(copy) { |gz| nil while gz.read(1.megabyte) }
    rescue Zlib::Error => e
      raise ExportError, "#{source} is damaged or still being written (#{e.message})"
    end

    def column_names(server_id)
      with_database(server_id) { MarketHistory.connection.schema_cache.columns(MarketHistory.table_name).map(&:name) }
    end

    def count_rows(server_id, first_day)
      values = aggregations(server_id)
      with_database(server_id) { month_rows(first_day).where(aggregation: values).count }
    end

    # The only index that helps with a time range starts with aggregation, so queries over the month have to filter on it.
    def aggregations(server_id)
      with_database(server_id) { MarketHistory.distinct.pluck(:aggregation) }
    end

    def month_rows(first_day)
      from = Time.utc(first_day.year, first_day.month)
      MarketHistory.where(timestamp: from...from.next_month)
    end

    def with_database(server_id, &block)
      raise ArgumentError, "Unknown server: #{server_id.inspect}" unless SERVERS.include?(server_id)

      Multidb.use(server_id.to_sym, &block)
    end
  end
end
