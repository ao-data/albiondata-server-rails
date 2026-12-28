require 'rails_helper'

RSpec.describe MarketHistoryExportService, type: :service do
  let(:dir) { Dir.mktmpdir }
  let(:archive) { File.join(dir, 'market_history_2024_01.sql.gz') }

  around do |example|
    names = %w[WEST EAST EUROPE].flat_map { |r| %w[HOST USER PASS DB EXPORT_PATH].map { |n| "MYSQL_#{r}_#{n}" } }
    saved = ENV.to_h.slice(*names)
    ENV['MYSQL_WEST_DB'] = 'aodp_test'
    ENV['MYSQL_EAST_DB'] = 'aodp_east_test'
    ENV['MYSQL_EUROPE_DB'] = 'aodp_europe_test'
    %w[WEST EAST EUROPE].each { |r| ENV["MYSQL_#{r}_EXPORT_PATH"] = dir }
    clear_rows
    Timecop.freeze(Time.utc(2024, 7, 2)) { example.run }
  ensure
    clear_rows
    names.each { |name| ENV[name] = saved[name] }
    FileUtils.remove_entry(dir)
  end

  def clear_rows
    %i[west east europe].each { |server| Multidb.use(server) { MarketHistory.delete_all } }
  end

  def add_row(time, server: :west, **attrs)
    Multidb.use(server) { create(:market_history, timestamp: time, **attrs) }
  end

  def rows(server = :west)
    Multidb.use(server) { MarketHistory.order(:timestamp).pluck(:timestamp) }
  end

  def contents(file = archive)
    Zlib::GzipReader.open(file, &:read)
  end

  def write_gz(file, text)
    Zlib::GzipWriter.open(file) { |gz| gz.write(text) }
  end

  def leftovers
    Dir.glob(File.join(dir, '*'), File::FNM_DOTMATCH).select { |f| File.file?(f) && !f.end_with?('.lock') }
  end

  describe '.export' do
    it 'exports exactly the requested month' do
      add_row(Time.utc(2023, 12, 31, 23, 59, 59))
      add_row(Time.utc(2024, 1, 1))
      add_row(Time.utc(2024, 1, 31, 23, 59, 59), aggregation: 1)
      add_row(Time.utc(2024, 2, 1))

      expect(described_class.export('west', '2024', '01')).to eq(file: archive, rows: 2, deleted: 0)
      expect(described_class.count_records(archive)).to eq(2)
      expect(contents).to include('2024-01-01 00:00:00', '2024-01-31 23:59:59')
      expect(rows.size).to eq(4)
      expect(leftovers).to eq([archive])
    end

    it 'writes multi-row inserts and no sandbox comment, so imports are fast and work with older clients' do
      3.times { |i| add_row(Time.utc(2024, 1, i + 1)) }
      described_class.export('west', 2024, 1)
      expect(contents).to start_with('INSERT')
      expect(contents.scan('INSERT').size).to eq(1)
    end

    it 'defaults to the month 6 months ago' do
      add_row(Time.utc(2024, 1, 15))
      expect(described_class.export('west')).to include(file: archive, rows: 1)
    end

    it 'writes an archive that can be imported again' do
      add_row(Time.utc(2024, 1, 15), item_id: "T4_O'BAG\\")
      before = Multidb.use(:west) { MarketHistory.all.map(&:attributes) }
      described_class.export('west', 2024, 1, true)
      expect(rows).to be_empty

      Multidb.use(:west) { MarketHistory.connection.execute(contents) }
      expect(Multidb.use(:west) { MarketHistory.all.map(&:attributes) }).to eq(before)
    end

    it 'writes an archive that can be imported over rows that are already there' do
      add_row(Time.utc(2024, 1, 15))
      add_row(Time.utc(2024, 1, 16))
      before = Multidb.use(:west) { MarketHistory.order(:id).map(&:attributes) }
      described_class.export('west', 2024, 1)
      Multidb.use(:west) do
        MarketHistory.first.destroy
        MarketHistory.connection.execute(contents)
        expect(MarketHistory.order(:id).map(&:attributes)).to eq(before)
      end
    end

    %w[west east europe].each do |server|
      it "uses the #{server} database" do
        add_row(Time.utc(2024, 1, 15), server: server.to_sym, item_id: "ITEM_#{server}")
        described_class.export(server, 2024, 1)
        expect(contents).to include("ITEM_#{server}")
      end
    end

    it 'dumps without locking the table' do
      add_row(Time.utc(2024, 1, 15))
      expect(Open3).to receive(:pipeline).and_wrap_original do |original, mysqldump, *rest, **opts|
        expect(mysqldump).to include('--single-transaction')
        expect(mysqldump.drop(1).join(' ')).not_to include('root:', '--password')
        original.call(mysqldump, *rest, **opts)
      end
      described_class.export('west', 2024, 1)
    end

    it 'creates the export directory' do
      ENV['MYSQL_WEST_EXPORT_PATH'] = File.join(dir, 'new', 'west')
      add_row(Time.utc(2024, 1, 15))
      expect(File).to exist(described_class.export('west', 2024, 1)[:file])
    end

    it 'does not create a missing export directory in production' do
      ENV['MYSQL_WEST_EXPORT_PATH'] = File.join(dir, 'new')
      allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new('production'))
      expect { described_class.export('west', 2024, 1) }.to raise_error(described_class::ExportError, /mounted/)
      expect(File).not_to exist(File.join(dir, 'new'))
    end

    it 'rejects a year without a month and a month without a year' do
      expect { described_class.export('west', 2024, nil, true) }.to raise_error(ArgumentError, /both/)
      expect { described_class.export('west', nil, 1, true) }.to raise_error(ArgumentError, /both/)
    end

    it 'rejects an unknown server and a missing export path' do
      expect { described_class.export('mars', 2024, 1) }.to raise_error(ArgumentError, /mars/)
      ENV['MYSQL_WEST_EXPORT_PATH'] = ''
      expect { described_class.export('west', 2024, 1) }.to raise_error(described_class::ExportError, /EXPORT_PATH/)
    end

    it 'raises instead of writing an empty archive' do
      expect { described_class.export('west', 2024, 1) }.to raise_error(described_class::ExportError, /No 2024-01 rows/)
      expect(leftovers).to be_empty
    end

    it 'raises when another export of the month is running' do
      add_row(Time.utc(2024, 1, 15))
      File.open(File.join(dir, '.market_history_2024_01.sql.gz.lock'), 'w') do |lock|
        lock.flock(File::LOCK_EX)
        expect { described_class.export('west', 2024, 1) }.to raise_error(described_class::ExportError, /Another export/)
      end
    end

    describe 'when the dump fails' do
      before do
        add_row(Time.utc(2024, 1, 15))
        write_gz(archive, "-- earlier file\n")
      end

      it 'reports the mysqldump error, and keeps the rows and the earlier file' do
        ENV['MYSQL_WEST_PASS'] = 'wrong'
        expect { described_class.export('west', 2024, 1, true) }.to raise_error(described_class::ExportError, /Access denied/)
        expect(rows.size).to eq(1)
        expect(contents).to eq("-- earlier file\n")
        expect(leftovers).to eq([archive])
      end

      it 'does the same when the record counts differ' do
        allow(described_class).to receive(:dump) { |_, _, target| write_gz(target, "-- nothing\n") }
        expect { described_class.export('west', 2024, 1, true) }.to raise_error(described_class::ExportError, /validation failed/)
        expect(rows.size).to eq(1)
        expect(contents).to eq("-- earlier file\n")
        expect(leftovers).to eq([archive])
      end
    end

    describe 'when the archive already exists' do
      before do
        add_row(Time.utc(2024, 1, 10))
        add_row(Time.utc(2024, 1, 11))
      end

      it 'keeps a complete archive when the rows have already been deleted' do
        described_class.export('west', 2024, 1, true)
        before = File.binread(archive)
        expect(described_class.export('west', 2024, 1, true)).to eq(file: archive, rows: 2, deleted: 0)
        expect(File.binread(archive)).to eq(before)
      end

      {
        'one INSERT per row' => ->(rows) { "/*M!999999\\- enable the sandbox mode */ \n" + rows.map { |r| "INSERT INTO `market_history` VALUES #{r};\n" }.join },
        'a line per row' => ->(rows) { "INSERT INTO `market_history` VALUES\n#{rows.join(",\n")};\n" },
        'all rows on one line' => ->(rows) { "INSERT INTO `market_history` VALUES #{rows.join(',')};\n" }
      }.each do |layout, build|
        it "reuses and deletes from an older archive with #{layout}" do
          add_row(Time.utc(2024, 1, 12), item_id: "T4_(O'BAG),\\;")
          described_class.export('west', 2024, 1)
          rows_sql = contents.lines.grep(/^\(/).map { |line| line.strip.chop }
          expect(rows_sql.size).to eq(3)
          write_gz(archive, build.call(rows_sql))
          before = File.binread(archive)

          expect(described_class.count_records(archive)).to eq(3)
          expect(described_class.export('west', 2024, 1, true)).to eq(file: archive, rows: 3, deleted: 3)
          expect(File.binread(archive)).to eq(before)
          expect(rows).to be_empty
        end
      end

      it 'finishes an interrupted delete without replacing the archive' do
        described_class.export('west', 2024, 1)
        before = File.binread(archive)
        Multidb.use(:west) { MarketHistory.first.destroy }
        expect(described_class.export('west', 2024, 1, true)).to eq(file: archive, rows: 2, deleted: 1)
        expect(File.binread(archive)).to eq(before)
        expect(rows).to be_empty
      end

      it 'refuses to replace it with fewer records' do
        described_class.export('west', 2024, 1, true)
        before = File.binread(archive)
        add_row(Time.utc(2024, 1, 12))
        expect { described_class.export('west', 2024, 1, true) }.to raise_error(described_class::ExportError, /only has 1/)
        expect(File.binread(archive)).to eq(before)
        expect(rows.size).to eq(1)
      end

      it 'moves the old file aside when there are more records to export' do
        described_class.export('west', 2024, 1)
        before = File.binread(archive)
        add_row(Time.utc(2024, 1, 12))
        expect(described_class.export('west', 2024, 1)).to include(rows: 3)
        backups = Dir[File.join(dir, '*.replaced-*')]
        expect(backups.map { |f| File.binread(f) }).to eq([before])
      end

      it 'moves a damaged file aside and exports again' do
        described_class.export('west', 2024, 1)
        damaged = File.binread(archive)[0...-10]
        File.binwrite(archive, damaged)
        expect(described_class.export('west', 2024, 1)).to include(rows: 2)
        expect(described_class.count_records(archive)).to eq(2)
        expect(File.binread(Dir[File.join(dir, '*.replaced-*')].first)).to eq(damaged)
      end
    end

    describe 'deleting' do
      it 'deletes only the exported month' do
        [Time.utc(2023, 12, 31), Time.utc(2024, 1, 1), Time.utc(2024, 1, 31, 23, 59, 59), Time.utc(2024, 2, 1)].each { |t| add_row(t) }
        expect(described_class.export('west', '2024', '01', true)).to include(rows: 2, deleted: 2)
        expect(rows).to eq([Time.utc(2023, 12, 31), Time.utc(2024, 2, 1)])
      end

      it 'works across batches' do
        stub_const("#{described_class}::ID_BATCH_SIZE", 2)
        5.times { |i| add_row(Time.utc(2024, 1, i + 1)) }
        expect(described_class.export('west', 2024, 1, true)).to include(deleted: 5)
        expect(rows).to be_empty
      end

      it 'keeps rows written after the export' do
        add_row(Time.utc(2024, 1, 10))
        late = Time.utc(2024, 1, 20)
        allow(described_class).to receive(:delete_archived_rows).and_wrap_original do |original, *args|
          add_row(late)
          original.call(*args)
        end
        expect(described_class.export('west', 2024, 1, true)).to include(deleted: 1)
        expect(rows).to eq([late])
      end

      it 'refuses months newer than the default month, before touching any file' do
        add_row(Time.utc(2024, 2, 1))
        expect { described_class.export('west', 2024, 2, true) }.to raise_error(ArgumentError, /Refusing to delete 2024-02/)
        expect(rows.size).to eq(1)
        expect(leftovers).to be_empty
      end
    end
  end

  describe '.delete_month' do
    before { add_row(Time.utc(2024, 1, 10)) }

    it 'deletes archived rows' do
      described_class.export('west', 2024, 1)
      expect(described_class.delete_month('west', '2024', '01')).to eq(1)
      expect(rows).to be_empty
    end

    it 'deletes nothing without an archive' do
      expect { described_class.delete_month('west', 2024, 1) }.to raise_error(described_class::ExportError, /does not exist/)
      expect(rows.size).to eq(1)
    end

    it 'deletes nothing when any archived value differs from the database' do
      add_row(Time.utc(2024, 1, 11), silver_amount: 777)
      described_class.export('west', 2024, 1)
      write_gz(archive, contents.sub(',777,', ',778,'))
      stub_const("#{described_class}::ID_BATCH_SIZE", 1)
      expect { described_class.delete_month('west', 2024, 1) }.to raise_error(described_class::ExportError, /Nothing deleted: 1 rows/)
      expect(rows.size).to eq(2)
    end

    it 'deletes nothing when the file has no market_history rows' do
      write_gz(archive, "INSERT INTO `gold_prices` VALUES\n(1,2);\n")
      expect { described_class.delete_month('west', 2024, 1) }.to raise_error(described_class::ExportError, /no market_history rows/)
    end

    it 'deletes nothing when the archive is damaged' do
      described_class.export('west', 2024, 1)
      File.binwrite(archive, File.binread(archive)[0...-4])
      expect { described_class.delete_month('west', 2024, 1) }.to raise_error(Zlib::Error)
      expect(rows.size).to eq(1)
    end

    it 'refuses recent months' do
      expect { described_class.delete_month('west', 2024, 2) }.to raise_error(ArgumentError, /Refusing/)
    end
  end

  describe '.copy_daily_to_monthly' do
    let(:latest) { File.join(dir, 'db_backup_2024-07-02T03_01_16.tgz') }
    let(:monthly) { File.join(dir, 'monthly_db_backup_2024-06.tgz') }

    before do
      write_gz(File.join(dir, 'db_backup_2024-06-30T03_01_39.tgz'), 'older')
      write_gz(latest, 'latest' * 1000)
      write_gz(File.join(dir, 'monthly_db_backup_2024-05.tgz'), 'earlier monthly')
    end

    it 'copies the latest daily, named for the previous month' do
      expect(described_class.copy_daily_to_monthly('west')).to eq(file: monthly, source: latest)
      expect(File.binread(monthly)).to eq(File.binread(latest))
      expect(leftovers.size).to eq(4)
    end

    it 'uses the previous year in January' do
      Timecop.freeze(Time.utc(2025, 1, 31)) do
        expect(described_class.copy_daily_to_monthly('west')[:file]).to end_with('monthly_db_backup_2024-12.tgz')
      end
    end

    it 'accepts another month, but not half of one' do
      expect(described_class.copy_daily_to_monthly('west', 2024, 7)[:file]).to end_with('monthly_db_backup_2024-07.tgz')
      expect { described_class.copy_daily_to_monthly('west', 2024) }.to raise_error(ArgumentError, /both/)
    end

    it 'never overwrites an existing monthly file' do
      write_gz(monthly, 'keep me')
      expect { described_class.copy_daily_to_monthly('west') }.to raise_error(described_class::AlreadyExistsError)
      expect(contents(monthly)).to eq('keep me')
    end

    it 'raises when there is no daily' do
      FileUtils.rm(Dir[File.join(dir, 'db_backup_*')])
      expect { described_class.copy_daily_to_monthly('west') }.to raise_error(described_class::ExportError, /No db_backup/)
    end

    [4, 20].each do |missing|
      it "leaves no monthly file when the daily is missing its last #{missing} bytes" do
        File.binwrite(latest, File.binread(latest)[0...-missing])
        expect { described_class.copy_daily_to_monthly('west') }.to raise_error(described_class::ExportError, /damaged/)
        expect(leftovers.size).to eq(3)
      end
    end
  end

  describe '.count_month' do
    it 'counts only the given month' do
      [Time.utc(2023, 12, 31), Time.utc(2024, 1, 1), Time.utc(2024, 1, 15), Time.utc(2024, 2, 1)].each { |t| add_row(t) }
      expect(described_class.count_month('west', '2024', '01')).to eq(2)
      expect(described_class.count_month('west', '2099', '01')).to eq(0)
    end
  end

  describe '.default_month' do
    it 'is 6 months ago, also at the end of a long month' do
      expect(described_class.default_month).to eq(Date.new(2024, 1, 1))
      Timecop.freeze(Time.utc(2024, 8, 31)) { expect(described_class.default_month).to eq(Date.new(2024, 2, 1)) }
    end
  end
end
