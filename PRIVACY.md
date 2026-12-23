# Privacy

Loppy has no account, no analytics, no advertising and no server of its own. The developer receives nothing from the app.

| What | Where it stays |
|---|---|
| Photos you add | Read in memory on your Mac while the window is open. Never stored, never sent. |
| Your pets (name, colors, shape, size, accessories, food, water, health, the day it moved in) | `~/Library/Application Support/io.github.filiphajduch420.loppy` on your Mac |
| A pet you save as a picture or a file | Only where you save it. The file has the same data as above and no photos. |
| Settings | The app's preferences on your Mac |

**Accessibility permission** (optional) is used only to read the position of the Dock. **The list of open windows** (position, size,
owning program, not their content) is read to know when the pet is covered and when a password or payment prompt is shown. Neither is
stored or sent.

**The only connection** is the update check. About once a day Loppy asks GitHub for the latest release, and downloads it if there is
one. Nothing about you, your pet or your Mac is sent along, but as with any request GitHub sees your IP address; see
[GitHub's privacy statement](https://docs.github.com/site-policy/privacy-policies/github-general-privacy-statement). You can switch
this off in Settings → About.

To remove everything, delete your pets in Settings, then delete the app and the folder above.

What you write in issues on GitHub is public.
