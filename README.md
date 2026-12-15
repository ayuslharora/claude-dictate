# ClaudeDictate

Claude Code's own `/voice` in any app. Hold **fn** and talk: the words appear at your
cursor as you say them. Let go to finish. Or tap fn twice to keep listening
until you press fn or Return. An optional **Dictate** button in the Touch Bar starts and stops it too. Hindi comes out in English
letters ("main ghar ja raha hoon"), never in Hindi script and never translated.

No Dock icon or menu bar icon. Separate from ClaudeTouchBar, which it doesn't touch.

## Set up

```sh
make install    # builds the app
make trust      # once: choose "Yes, I trust this folder", then type /exit
make login      # opens Dictate whenever you log in
make button     # optional: the Touch Bar button
```

For the button, also go to System Settings > Keyboard > Touch Bar Settings > Customize Control Strip: drag
**Quick Actions** into the Touch Bar. On the first use, allow ClaudeDictate under **Microphone**
and **Accessibility** (it presses Cmd+V for you and notices the fn key).

For the fn key, set System Settings > Keyboard > "Press 🌐 key to" to **Do Nothing**, or macOS may
open its emoji picker too. Wait for the Tink before you talk. A single quick tap, or fn with
another key, doesn't record.

Return ends a recording without reaching the app you're in, so it can't send half a message. If you
press it while the text is still being finished, it is passed on once the text is complete.

By default fn also changes what the Touch Bar shows. `make fn-quiet` makes it stay as it is; System
Settings > Keyboard > Touch Bar Settings > "Press and hold fn key to" changes it back.

If macOS refuses the microphone without ever asking, check `nvram boot-args`. With
`amfi_get_out_of_my_way=1` set, macOS never shows the question for apps that Apple didn't sign.

Esc throws the recording away and takes back the words it typed. If there is text right before
your cursor, Dictate adds a space first.

While the microphone is on, a small wave at the bottom of the screen follows your voice. For that
the app measures how loud the microphone is; it doesn't keep or send the sound.

| Sound | Meaning |
|---|---|
| Tink | Listening, start talking |
| Pop | Stopped, the text is on its way |
| Basso | It didn't work, try again. If you clicked or typed meanwhile, the full text is copied: press Cmd+V |

Saying nothing is fine: Dictate stays silent. You get a notification only when it can't work until you
fix something, such as a blocked microphone.

## How it works

The app keeps one hidden Claude Code session, with no tools and none of your hooks, plugins or
MCP servers. The Quick Action makes it start and stop `/voice`. The add-on in `mod/` takes the
words before they are sent as a prompt. If they hold Hindi script, Claude Haiku rewrites it in
English letters.

While you talk, the app types the words so far, with a quick conversion of its own for Hindi, and
corrects them at the end. It deletes only what it typed: if you click, type or switch apps, it
stops and leaves the full text on the clipboard. If no words came in early, it pastes the finished
text and puts your clipboard back.

- `/voice` streams audio to Anthropic and doesn't count toward your Claude limits. The Hindi
  rewrite uses a little.
- The hidden session uses about 200 MB of memory. `make stop` quits it; the next tap starts it.
- `~/.claude-dictate/log.txt` holds times and problems, never what you said.

`make uninstall` removes everything.
