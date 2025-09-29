# frozen_string_literal: true

module Yoker
  module Generators
    module Database
      class Sqlite
        attr_reader :config, :shell

        def initialize(config, shell)
          @config = config
          @shell = shell
        end

        def generate
          generate_database_yml
          generate_sqlite_optimizations if needs_optimizations?
          create_database_directory
          generate_backup_script if config[:backup_existing]
        end

        private

        def generate_database_yml
          shell.template(
            "config/database_sqlite.yml.erb",
            "config/database.yml",
            {
              app_name: config[:app_name],
              database_path: database_path,
              timeout: database_timeout,
              pool_size: database_pool_size,
              pragmas: sqlite_pragmas
            }
          )
        end

        def generate_sqlite_optimizations
          shell.template(
            "config/sqlite_optimizations.rb.erb",
            "config/initializers/sqlite_optimizations.rb",
            {
              pragmas: sqlite_performance_pragmas,
              development_mode: true
            }
          )
        end

        def create_database_directory
          db_dir = File.dirname(database_path_full)
          Dir.mkdir(db_dir) unless Dir.exist?(db_dir)

          # Create .gitkeep for empty db directory
          gitkeep_path = File.join(db_dir, ".gitkeep")
          File.write(gitkeep_path, "") unless File.exist?(gitkeep_path)
        end

        def generate_backup_script
          shell.template(
            "scripts/sqlite_backup.sh.erb",
            "bin/sqlite-backup",
            {
              app_name: config[:app_name],
              database_path: database_path_full,
              backup_directory: "db/backups"
            }
          )

          # Make executable
          File.chmod(0o755, "bin/sqlite-backup") if File.exist?("bin/sqlite-backup")
        end

        def database_path
          "db/#{config[:app_name]}_development.sqlite3"
        end

        def database_path_full
          File.join(Dir.pwd, database_path)
        end

        def database_timeout
          5000 # 5 seconds
        end

        def database_pool_size
          # SQLite doesn't benefit from large connection pools
          ENV.fetch("RAILS_MAX_THREADS", 5).to_i
        end

        def sqlite_pragmas
          {
            # Basic pragmas for development
            "journal_mode" => "WAL",
            "synchronous" => "NORMAL",
            "cache_size" => "-64000", # 64MB cache
            "temp_store" => "memory",
            "mmap_size" => "268435456" # 256MB mmap
          }
        end

        def sqlite_performance_pragmas
          {
            # Performance-focused pragmas for development
            "journal_mode" => "WAL",
            "synchronous" => "NORMAL",
            "cache_size" => "-64000",
            "temp_store" => "memory",
            "mmap_size" => "268435456",
            "page_size" => "4096",
            "auto_vacuum" => "INCREMENTAL",
            "wal_autocheckpoint" => "1000",
            "optimize" => nil # Run PRAGMA optimize on connection
          }
        end

        def needs_optimizations?
          # Always generate optimizations for development
          # SQLite can benefit significantly from proper PRAGMA settings
          true
        end
      end
    end
  end
end
