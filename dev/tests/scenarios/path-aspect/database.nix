# Path-based aspect module for testing.
# Used by path-aspect scenario to verify aspects accept ./path imports.
{
  description = "Database aspect from path";
  nixos = {test.database = true;};
}
