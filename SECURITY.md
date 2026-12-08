# Security

Found a security problem? Please [report it privately](https://github.com/maurocl2004-arch/pixel-theater/security/advisories/new), not in a
public issue. Only the newest version gets fixes, so run `git pull` and `./start` first.

## What the app can do on your Mac

- It reads the sessions that Claude Code keeps in `~/.claude`. It never changes them.
- It makes no connections itself. For your usage limits it runs `claude -p /usage`, the same page you see in Claude Code.
- It controls Terminal, which macOS asks you about first. It only types there after you click, drag or press return in its window, and
  only into an empty prompt, one whose text it showed you first, a question that is still the one you saw, or a new window to open a
  project or resume a session.
- It saves its own settings on your Mac, such as the tokens per project, the offices and the tasks you marked as done.

Problems in how it reads names, tasks and prompts and types them into Terminal matter most.
