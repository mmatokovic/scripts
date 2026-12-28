# Scripts

This is my personal script collection.

## Migrate a Git repository

On Windows with Git and PowerShell installed, run `migrate_repo.bat` and enter
the source and destination repository URLs. HTTPS and SSH URLs are supported;
use Git's normal credential or SSH configuration rather than embedding secrets
in URLs.

The script copies branches and tags (not issues, pull requests, or settings).
It uses an isolated temporary bare clone, reports Git failures, and cleans up
its own temporary directory. If PowerShell script execution is restricted by
your environment, follow its policy; the wrapper does not bypass restrictions.
