# Pixel Theater

A small Mac window with a pixel-art office building: one office per Claude Code session running in Terminal. You see at a glance who is
working, who needs you and who got cut off, and you can answer, resume and hand out tasks without leaving the window.

![Three offices in one building: a team in a kitchen, a film set, and somebody who is stuck](docs/office.png)

## Install

You need a Mac with Claude Code, used in the Terminal app, and Apple's command line tools (`xcode-select --install`). It was made
and tested on macOS 26 with Claude Code 2.1. There is nothing else to install.

    git clone https://github.com/maurocl2004-arch/pixel-theater.git
    cd pixel-theater
    ./start

That builds `Pixel Theater.app` in this folder and opens it. Drag the app to the Dock to start it from there; leave it in the folder.

The first time, macOS asks whether Pixel Theater may control Terminal. Allow it: everything you click or type needs it. After a
rebuild macOS may ask again.

## What you see

| Room | Meaning |
| --- | --- |
| Blue, typing | Working. The icon shows with what: a command, writing, reading, searching, the web, helpers |
| Blue, dots in the bubble | Thinking |
| Yellow, waving, red `!` | Waiting for you: permission, a question, or an open menu |
| Orange, hands in the hair, paper everywhere | Stuck: mid-task, but nothing has happened for 5 minutes |
| Dark, plug pulled out, orange tape | Cut off by the connection, the API or the Mac sleeping |
| Grey, pause sign, orange tape | Stopped mid-task: you pressed Esc, or the Terminal was closed |
| Red, fallen over | Failed: usage limit (with the reset time), login or billing |
| Green | Done. After a minute the lead moves to the armchair |

**The board** shows the tasks in at most three lines each, and how long ago you gave them. Hold the mouse on one to read all of
it. Messages such as "yes" or "continue" are not tasks. With orange tape the unfinished tasks are orange with a ✕. When the
session is done the board is empty.

**The team.** With more than one task the room gets bigger and everybody sits around the same desk, one person per task: what you
asked, what you added while it was busy, what is still in line, and running subagents. The colour in front of a task is the shirt
of whoever does it. Claude Code does not record which of those tasks is finished, so everybody stays until the whole turn is done,
or until you say that a task is.

**Progress.** "Step 14" counts the tools Claude used for this turn. There is no percentage, because Claude Code does not know one.

**The usage bar** shows how much of your plan's session and weekly limits is used, refreshed every five minutes.

**Tokens.** Each room shows what its project used so far, and the title bar the total. That is what Claude wrote plus what was new
for it to read. The conversation so far, which is sent again with every step, is left out because it would be nearly everything;
hold the mouse on a room or on the total to see it. Counting starts with the transcripts that are on your Mac when you first open it.

**And for fun:**

- An office fits its project, going by the name: a film project gets a film set, a recipe app a kitchen, a game an arcade. There are
  thirteen kinds, and every project has its own wallpaper, floor and curtains.
- All offices are in one building, with corridors between them. For every new task somebody comes in from the street, climbs the stairs
  and walks through the office door, which opens and closes. Stacked offices also have a lift.
- Everybody has a name. They think about what they are doing, talk to each other and call other offices. These are fixed sentences in
  the app, so they cost no tokens.
- People get coffee, tea or water, the light follows the time of day, and a finished session gets confetti and a sound.
- Over about five months the workers bring thirteen things along, from a plant and a clock to a skateboard and the office dog.

## What you can do

- **Answer a question.** Click one of the choices, or type your own answer and press Return. With several questions at once you
  answer all of them in your own words.
- **OK** answers a permission prompt with a one-time "Yes". The button only appears when the whole request fits in the window.
- **Resume** continues a session that was cut off, in a new Terminal window if the old one was closed. Closed sessions stay for
  24 hours or until you press Dismiss.
- **Give a task** with the pencil in the title bar. It shows a text field in every running room.
- **Drag a task** up or down on the board. Claude is told the new order, most important first.
- **Click a task** for "Do this first", "Change this task", "It is done" and "Remove this task". Changing puts the text in a field
  where you can edit it or add to it; Escape cancels. "It is done" only takes it off the board, Claude is not told.
- **Click a room** to bring its Terminal tab to the front. In a finished room, clicking the office shows a short summary on the
  board, and clicking the name opens the tab.
- **The pin** in the title bar keeps the window on top of everything. Without it, it goes behind other windows like any other, and a
  click on the Dock icon brings it back.
- **Drag the window** anywhere, from any other spot. At the top or bottom edge the rooms stand in a row, at the sides they are stacked.
- **Drag an edge or corner** to make everything bigger or smaller.

Claude reads messages about tasks at its next step, so a task it already started may still get done. Nothing is sent when you
have something half-typed in that session, or when what is on its screen has changed.

## How it works

It is a plain Swift app without dependencies. It reads `~/.claude/sessions` (which sessions run, and whether they are busy) and
`~/.claude/projects` (the transcripts), and changes no Claude Code setting. It controls Terminal to switch tabs, to read open
questions, and to type what you click or write.

Pixel Theater itself sends nothing over the internet. For the usage bar it runs `claude -p "/usage"`, with which Claude Code asks
Anthropic for your limits. That costs no tokens.

The status files and the layout of the questions are not documented features of Claude Code, so an update could break parts of this.

    ./start --list   what it sees right now and the tokens per project, as text
    ./start --demo   every state at once
    ./start --test   checks the logic
    ./start --stop   closes the window

## License

[MIT](LICENSE). This is a hobby project, not made or endorsed by Anthropic.
