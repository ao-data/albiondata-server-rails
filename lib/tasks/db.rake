
namespace :aodp do
  namespace :db do
    desc "migrate"
    task migrate: :environment do
      [:east, :west, :europe].each do |server|
        Multidb.use(server) do
          puts "Setting up the database for #{server}..."
          # invoke only runs a task once per process; reenable so every region migrates.
          Rake::Task["db:migrate"].reenable
          Rake::Task["db:migrate"].invoke
        end
      end
    end

  end
end
