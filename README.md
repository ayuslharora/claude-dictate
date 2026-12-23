<p align="center">
  <img src="docs/demo.gif" alt="Holding fn and speaking. The words appear in a message as they are said, first in English, then in Hindi, which comes out in English letters. A small glass pill shows a moving orange wave." width="100%">
</p>

<h1 align="center">ClaudeDictate</h1>

<p align="center">
  <b>Hold fn and talk. The words appear at your cursor, in any Mac app.</b><br>
  It uses Claude Code's own <code>/voice</code>, so there is no extra subscription and no speech model to download.
</p>

<p align="center">
  <img alt="macOS 13 or later" src="https://img.shields.io/badge/macOS-13%2B-121C4D">
  <img alt="Needs Claude Code" src="https://img.shields.io/badge/needs-Claude%20Code-121C4D">
  <img alt="Swift, no dependencies" src="https://img.shields.io/badge/Swift-no%20dependencies-FF7A29">
  <img alt="Hindi in, English letters out" src="https://img.shields.io/badge/Hindi-in%20English%20letters-FF7A29">
</p>

**Install it** by pasting this line into Terminal (you need [Homebrew](https://brew.sh)):

```sh
brew install ayuslharora/tap/claude-dictate && brew services start claude-dictate
```

Then follow [the few steps after installing](#install), where you'll also find a direct download.

## What you get

- **Words as you say them.** They land at your cursor while you talk, and fix themselves as
  `/voice` hears more.
- **Hindi in English letters.** Say "मैं घर आ रहा हूँ" and get `main ghar aa raha hoon`. It is never
  translated and never in Hindi script. Mix both languages freely.
- **No ums.** "Um, I think, uh, we should go" comes out as `I think we should go`. Words you may mean,
  such as "oh", "hmm" and "like", stay.
- **Every app.** Notes, Mail, your browser, VS Code, the terminal.
- **Out of your way.** No Dock icon, no menu bar icon. Say nothing and it stays silent.
- **Careful with your text.** It deletes only what it typed itself. Click or type while it writes,
  and it stops there; <kbd>⌥</kbd> + <kbd>V</kbd> types the whole text where you want it. It never
  reads or changes your clipboard.

## How to use it

| Press | What happens |
|---|---|
| **Hold** <kbd>fn</kbd> | Talk, then let go to finish |
| **Double-tap** <kbd>fn</kbd> | Keeps listening until you press <kbd>fn</kbd> or <kbd>return</kbd> |
| <kbd>return</kbd> | Finishes the recording without sending your message. Press it again to send |
| <kbd>esc</kbd> | Throws the recording away and takes back the words it typed |
| <kbd>⌥</kbd> + <kbd>V</kbd> | Types your last dictation again, for when no text box was selected or you clicked away |

Wait for the *tink* before you talk. A single quick tap does nothing, and <kbd>fn</kbd> with another
key, such as <kbd>delete</kbd>, works as usual.

### What you see

A small glass pill at the bottom of your screen. It bends whatever is behind it, and clicks go
straight through.

| <img src="docs/listening.gif" width="380" alt="Glass pill with an orange wave moving over lines of text"> | <img src="docs/finishing.gif" width="380" alt="Glass pill with three orange dots rolling one after the other"> |
|:---:|:---:|
| **Listening.** The wave follows your voice | **Finishing.** The last corrections are on their way |

### What you hear

| Sound | Meaning |
|---|---|
| **Tink** | Listening, start talking |
| **Pop** | Stopped |
| **Basso**, a low note | It didn't work, try again. If no text box was selected, or you clicked or typed meanwhile, press <kbd>⌥</kbd> + <kbd>V</kbd> for the full text |

A notification appears only when something needs you, such as a blocked microphone.

## Install

You need **macOS 13 or later** on Apple silicon or Intel, and **Claude Code** signed in with a
claude.ai account. So far it has been tested on one Mac: an M1 MacBook Pro with macOS 26. The glass that
bends light needs macOS 26; before that you get a plain clear pill.

**With [Homebrew](https://brew.sh),** one line in Terminal:

```sh
brew install ayuslharora/tap/claude-dictate && brew services start claude-dictate
```

**Or download it:** get **ClaudeDictate.zip** from the
[latest release](https://github.com/ayuslharora/claude-dictate/releases/latest), unzip it, move the app to
Applications and open it. It isn't notarized by Apple, so macOS stops it the first time: click **Done**, then
**Open Anyway** in System Settings → Privacy & Security.

The app asks before it lets Claude Code use its own empty folder, and whether to open at login.

<details>
<summary>Building it from source</summary>

You need Apple's Command Line Tools.

```sh
git clone https://github.com/ayuslharora/claude-dictate && cd claude-dictate
make install    # builds it and copies it to ~/Applications
make login      # starts it, now and whenever you log in
```
</details>

Then:

1. **Allow Accessibility** when macOS asks. Dictate uses it to notice fn and to type for you.
2. **Free the fn key:** System Settings → Keyboard → "Press 🌐 key to" → **Do Nothing**.
   Otherwise macOS may open its emoji picker too.
3. **Hold fn** and allow the **Microphone**.

<details>
<summary>With a Touch Bar</summary>

By default fn also changes what the Touch Bar shows. `make fn-quiet` makes it stay as it is. To change
it back, use System Settings → Keyboard → Touch Bar Settings → "Press and hold fn key to".

`make button` adds a **Dictate** button that starts and stops a recording. To see it, drag **Quick
Actions** into the Touch Bar under Touch Bar Settings → Customize Control Strip.
</details>

<details>
<summary>Keeping the permissions across rebuilds</summary>

macOS ties permissions to an app's signature. If your keychain has the code-signing certificate named
in the `Makefile` (`CERT`, self-signed is fine), the permissions survive every rebuild. Without one, each
changed build counts as a new app, and macOS asks again.
</details>

<details>
<summary>macOS refuses the microphone without ever asking</summary>

Run `nvram boot-args`. With `amfi_get_out_of_my_way=1` set, macOS never shows the question for apps that
Apple didn't sign.
</details>

## How it works

```mermaid
flowchart LR
  fn["You hold fn<br/>and talk"] --> voice["/voice in a hidden<br/>Claude Code session"]
  voice -- "words so far" --> live["Typed at<br/>your cursor"]
  voice -- "finished text" --> hindi{"Hindi<br/>script in it?"}
  hindi -- no --> final["Last corrections<br/>at your cursor"]
  hindi -- yes --> haiku["Claude Haiku writes it<br/>in English letters"] --> final
```

The app keeps one Claude Code session running out of sight, with no tools and none of your hooks,
plugins or MCP servers. A small add-on in `mod/` reads the words as `/voice` writes them and passes them
to the app before anything is sent as a prompt.

- **Cost.** `/voice` doesn't count toward your Claude limits. Only finished text with Hindi script in
  it makes one short Haiku request.
- **Memory.** The hidden session uses about 200 MB. `make stop` quits it.

## Privacy

- **Your voice** goes to Anthropic through Claude Code's `/voice`. Dictate itself measures only how loud
  the microphone is, for the wave, and keeps none of it.
- **Your keys.** It watches for fn. Other keys are noticed only while fn is down or a recording runs, and
  never recorded. Return and Esc are held back only until the text is finished.
- **Your text.** It looks at the letters just before the cursor, to add a missing space and to check
  that it deletes only its own words. Your last dictation stays in memory for <kbd>⌥</kbd> + <kbd>V</kbd>, until the next one
  or until Dictate quits. Nothing is saved to disk.
- **The log,** `~/.claude-dictate/log.txt`, holds times and problems, never what you said.

## Good to know

- **It needs the internet.** If the connection drops while you talk, those words are lost.
- **It leans on things that can change:** how `/voice` behaves today, and private parts of macOS for the
  glass. If macOS changes, you get a plain pill. If `/voice` changes, dictation can stop until it's updated.

## For tinkering

| Command | What it does |
|---|---|
| `make wave` | Shows the pill for four seconds, without the microphone |
| `make start`, `make stop` | Starts or quits Dictate |
| `scripts/demo.sh` | Films the pictures on this page again. Needs `ffmpeg` |
| `make uninstall` | Removes the app, its log and its permissions |

The demo shows the app's real pill and its real Hindi conversion over a sample message, with a made-up voice.

---

[MIT licence](LICENSE). A personal project, not affiliated with or endorsed by Anthropic.
