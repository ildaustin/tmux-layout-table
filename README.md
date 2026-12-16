# tmux-layout-table

Versioned tmux layouts kept in a single JSON table. Each entry names a session
and an ordered list of windows, so a repeatable workspace is a config change
rather than a remembered keystroke sequence.

    bin/tmux-up --layout logs --dry-run

The dry run prints the tmux calls without touching a server; drop the flag to
create the session. `--list` and `--validate` inspect the table. Nothing is
installed and an existing session is never rewritten.
