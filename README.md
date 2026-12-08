<div align="center">

<img src="docs/icon.png" width="112" alt="">

# Pixel Theater

**A tiny pixel-art office for every Claude Code session on your Mac.**

See who is working, who needs you and who got cut off. Answer, resume and hand out tasks in the same window.

[Install](#install) · [What you see](#what-you-see) · [Meet the team](#meet-the-team) · [What you can do](#what-you-can-do) · [How it works](#how-it-works) · [☕ Donate](#buy-the-office-a-coffee)

</div>

![Three offices in one building: a team at work in a kitchen, somebody stuck in a shop, and a finished project with a small theatre](docs/office.png)

With four sessions open, every Terminal window looks the same. One has been waiting for your OK for ten minutes, another lost its
connection, and you find out when you happen to look. Pixel Theater gives each session an office, so one look is enough.

## Install

You need a Mac with Claude Code, used in the Terminal app, and Apple's command line tools (`xcode-select --install`).

```sh
git clone https://github.com/maurocl2004-arch/pixel-theater.git
cd pixel-theater
./start
```

That builds `Pixel Theater.app` in this folder and opens it. Drag the app to the Dock to start it from there; leave it in the folder.
To look around first, `./start --demo` shows every state with made-up projects.

The first time, macOS asks whether Pixel Theater may control Terminal. Allow it: everything you click or type needs it. After a
rebuild macOS may ask again. It was made and tested on macOS 26 with Claude Code 2.1.

## What you see

The colour of the office tells you how it is going.

<table>
<tr>
<td width="50%" valign="top"><img src="docs/status-working.png" alt="A blue office with a team typing around one table"><br><b>Working.</b> The icon shows with what: a command, writing, reading, searching, the web or helpers.</td>
<td width="50%" valign="top"><img src="docs/status-thinking.png" alt="A blue office where somebody sits thinking, with dots in the bubble"><br><b>Thinking.</b> Dots in the bubble.</td>
</tr>
<tr>
<td valign="top"><img src="docs/status-waiting.png" alt="A yellow office where somebody waves next to a red exclamation mark"><br><b>Needs you.</b> Permission, a question or an open menu.</td>
<td valign="top"><img src="docs/status-stuck.png" alt="An orange office where somebody sits with their hands in their hair"><br><b>Stuck.</b> In the middle of a task, but nothing has happened for 5 minutes.</td>
</tr>
<tr>
<td valign="top"><img src="docs/status-cutoff.png" alt="A dark office with the plug pulled out and orange tape in front"><br><b>Cut off.</b> By the connection, the API or the Mac sleeping.</td>
<td valign="top"><img src="docs/status-stopped.png" alt="A grey office with a pause sign and orange tape in front"><br><b>Stopped.</b> You pressed Esc, or the Terminal was closed.</td>
</tr>
<tr>
<td valign="top"><img src="docs/status-failed.png" alt="A red office where somebody lies on the floor"><br><b>Failed.</b> Usage limit (with the reset time), login or billing.</td>
<td valign="top"><img src="docs/status-done.png" alt="A green office where somebody relaxes in the armchair"><br><b>Done.</b> After a minute the lead moves to the armchair.</td>
</tr>
</table>

### The board

<img src="docs/team.png" width="396" align="right" alt="An office with four tasks on the board, the team behind the table, a helper and somebody who waits in line">

The board shows what you asked, what you added while it was busy, what is still in line, and running subagents. Everything on it has
its own worker, and the colour in front of a task is the shirt of whoever does it.

Ask Claude a question, and the short answer comes on a second board, a whiteboard below the tasks.

Below the office you see the step Claude is at and the tokens the project used. Bars at the top show how much of your plan's session
and weekly limits is gone.

<br clear="both">

<details>
<summary><b>More about the board, the steps and the tokens</b></summary>

- **The board** shows a task in at most three lines, and how long ago you gave it. Hold the mouse on one to read all of it. Messages
  such as "yes" or "continue" are not tasks. With orange tape the unfinished tasks are orange with a ✕. When the session is done the
  board is empty.
- **The second board** shows how Claude's reply to your question begins, until you give the next task. Hold the mouse on it to read more.
  When you ask something in between other work, it shows the part of the reply that is about your question, or nothing if it cannot find one.
- **Extra people** come for subagents, for tasks in line and when all four are busy. They stay until the whole turn is done, or until
  you say that a task is. Claude Code does not record which of the tasks is finished.
- **Steps** count the tools Claude used for this turn. There is no percentage, because Claude Code does not know one.
- **Tokens** are what Claude wrote plus what was new for it to read. The conversation so far, which is sent again with every step, is
  left out because it would be nearly everything; hold the mouse on a room or on the total to see it. Counting starts with the
  transcripts that are on your Mac when you first open the app.
- **The usage bars** are refreshed every five minutes.

</details>

## Meet the team

Four people always stay in every office, also when there is nothing to do. Your task goes to whoever fits best and is free. Each project
keeps its own four, with the same faces and names.

<table>
<tr>
<td width="25%" valign="top"><img src="docs/staff-coder.png" alt="Somebody with headphones"><br><b>The coder</b> wears headphones and does everything the others don't.</td>
<td width="25%" valign="top"><img src="docs/staff-designer.png" alt="Somebody with a red beret"><br><b>The designer</b> wears a beret and gets colours, buttons, pages and photos.</td>
<td width="25%" valign="top"><img src="docs/staff-tester.png" alt="Somebody with a yellow helmet"><br><b>The tester</b> wears a helmet and gets bugs, errors and checks.</td>
<td width="25%" valign="top"><img src="docs/staff-writer.png" alt="Somebody with a green visor"><br><b>The writer</b> wears a visor and gets texts, titles and translations.</td>
</tr>
</table>

The lead sits at the head of the table and shows how the session is doing. This is all for show: who gets a task changes nothing about
what Claude does.

## What you can do

### Answer with one click

Click a choice, or type your own answer. A permission prompt gets an OK button.

<table>
<tr>
<td width="50%" valign="top"><img src="docs/question.png" alt="A yellow office with a question and two choices below it"></td>
<td width="50%" valign="top"><img src="docs/answered.png" alt="The same office in blue, back at work"></td>
</tr>
</table>

### Pick up where the connection dropped

Resume continues the session, in a new Terminal window if the old one was closed.

<table>
<tr>
<td width="50%" valign="top"><img src="docs/cut.png" alt="A dark office with orange tape and a Resume button"></td>
<td width="50%" valign="top"><img src="docs/resumed.png" alt="The same office with the lights on and everybody at work"></td>
</tr>
</table>

### Look from closer by

Scroll up or pinch to zoom in on what is under the pointer, and scroll down to see all offices again. Zoomed in you drag to look around,
or swipe sideways to go along the offices.

![The window zooms in from three offices to one, until you can see everybody's face, and back](docs/zoom.gif)

### Run the office

- **Open a project** with the menu (☰) in the title bar. It lists every folder you used Claude Code in. One that is already open comes to
  the front, any other starts a new chat in a new Terminal window. "New project…" asks for a name and makes the folder for you.
- **Give a task** with the pencil in the title bar.
- **Drag a task** up or down on the board. Claude is told the new order, most important first.
- **Click a task** to do it first, change it, mark it as done or remove it.
- **Click a room** to bring its Terminal tab to the front.
- **Put the window anywhere.** At the top or bottom of the screen the offices stand in a row, at the sides they are stacked. Drag an
  edge to make everything bigger or smaller, and use the pin to keep it on top. All offices always fit on the screen: when there are too many
  for the size you chose, everything gets a bit smaller.

<details>
<summary><b>Good to know</b></summary>

- With several questions at once you answer all of them in your own words.
- OK gives a one-time "Yes". The button only appears when the whole request fits in the window.
- Closed sessions that were cut off stay for 24 hours, or until you press Dismiss.
- "It is done" only takes a task off the board; Claude is not told. When you change a task, Escape cancels.
- In a finished room, clicking the office shows a short summary on the board, and clicking the name opens the tab.
- Zoomed in, dragging an office moves the view. The title bar still moves the window.
- Without the pin the window goes behind other windows like any other, and a click on the Dock icon brings it back.
- Claude reads messages about tasks at its next step, so a task it already started may still get done.
- Nothing is sent when what is on a session's screen has changed, or when something is in its input box. The app cannot see whether that is
  half-typed text or a grey suggestion from Claude Code, so it shows you the text. Send again to type over it.

</details>

## It is also just fun to watch

<img src="docs/stairs.gif" width="320" align="right" alt="A helper comes in from the street, climbs the stairs and walks through the office door">

**Extra work, extra people.** Somebody comes in from the street, climbs the stairs and walks through the office door.

**They have names and opinions.** They think out loud, talk to each other and call other offices. These are fixed sentences in the
app, so they cost no tokens.

**The office lives.** People get coffee, tea or water, the light follows the time of day, and a finished session gets confetti and a
sound.

**It fills up.** Over about five months the workers bring thirteen things along, from a plant and a clock to a skateboard and the
office dog.

**Every window has its own view.** The one in an office fits the project, and windows close to each other never look out on the same thing.

<br clear="both">

### Now and then somebody is lost

![A courier brings 400 rubber ducks, the lead says they only need one, and the courier finds out it is the wrong building](docs/courier.png)

### Every project gets its own kind of office

The name of the project decides: a film project gets a film set, a recipe app a kitchen, a game an arcade.

![Twelve kinds of offices, among them a film set, a stage, a kitchen, a photo studio, an arcade and a server room with a robot](docs/offices.png)

<details>
<summary><b>The whole building at night</b></summary>
<br>
<p align="center"><img src="docs/night.png" width="480" alt="Three stacked offices at night, with a staircase and a lift on every floor"></p>
</details>

## How it works

It is a plain Swift app without dependencies. It reads `~/.claude/sessions` (which sessions run, and whether they are busy) and
`~/.claude/projects` (the transcripts), and changes no Claude Code setting. It controls Terminal to switch tabs, to read open
questions, and to type what you click or write.

**Your work stays on your Mac.** Pixel Theater itself sends nothing over the internet. For the usage bars it runs
`claude -p "/usage"`, with which Claude Code asks Anthropic for your limits. That costs no tokens.

The status files and the layout of the questions are not documented features of Claude Code, so an update could break parts of this.

| Command | What it does |
| --- | --- |
| `./start` | Builds the app if needed and opens it |
| `./start --demo` | Shows every state at once, with made-up projects |
| `./start --list` | Prints what it sees right now and the tokens per project |
| `./start --test` | Checks the logic |
| `./start --stop` | Closes the window |

## Buy the office a coffee

<table>
<tr>
<td width="50%"><a href="https://ko-fi.com/mauroclaessens"><img src="docs/coffee.png" alt="Two people walk back from the coffee machine with a full cup, and one says: Thank you!"></a></td>
<td width="50%" align="center">
<h3>They run on coffee</h3>
<p>Pixel Theater is free and stays free.<br>If it saves you time or makes you smile,<br>you can buy the team a coffee.</p>
<a href="https://ko-fi.com/mauroclaessens"><img src="https://storage.ko-fi.com/cdn/kofi3.png?v=3" height="44" alt="Buy me a coffee at ko-fi.com"></a>
</td>
</tr>
</table>

<!-- donate -->

<img src="docs/donate.png" width="600" alt="A QR code for your banking app. The name and the account number are below.">

Are you reading this on your phone? Then copy the account number of mauro claessens:

```text
BE27 0018 7658 8773
```

<!-- /donate -->

## License

[MIT](LICENSE). This is a hobby project, not made or endorsed by Anthropic. The projects in the pictures are made up.
