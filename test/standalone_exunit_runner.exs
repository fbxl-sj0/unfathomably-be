# Project: Unfathomably backend test support
# File: standalone_exunit_runner.exs
# Purpose: Run one self-contained ExUnit file without database bootstrap.
# Responsibilities: Start ExUnit and load one test file under the test tree.
# Does not contain: Integration-test setup, application startup, or migrations.

ExUnit.start()

test_path = System.fetch_env!("UNFATHOMABLY_ISOLATED_EXUNIT_FILE")
test_root = Path.expand("test")
expanded_test_path = Path.expand(test_path)
relative_test_path = Path.relative_to(expanded_test_path, test_root)

unless relative_test_path != expanded_test_path and File.regular?(expanded_test_path) do
  raise ArgumentError, "test path must name a file inside the test directory"
end

Code.require_file(expanded_test_path)

# end of standalone_exunit_runner.exs
