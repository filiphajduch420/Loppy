<p align="center"><img src="docs/media/icon.png" width="150" alt=""></p>
<h1 align="center">Loppy</h1>
<p align="center"><b>Your own cat, dog or rabbit, living on your Mac.</b><br>
A small, native desktop pet that looks like the animal you have at home.</p>
<p align="center">
  <a href="https://github.com/filiphajduch420/Loppy/releases/latest"><img src="https://img.shields.io/github/v/release/filiphajduch420/Loppy?label=download&color=f0884a" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-26%20or%20later-4a9fe0" alt="macOS 26 or later">
  <img src="https://img.shields.io/badge/Swift-6-ee8256" alt="Swift 6">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-5db36f" alt="MIT License"></a>
</p>
<p align="center">
  <a href="#install">Install</a> · <a href="#what-it-looks-like">What it looks like</a> · <a href="#privacy">Privacy</a> ·
  <a href="#build-from-source">Build from source</a> · <a href="https://filiphajduch.dev/apps/loppy/">Website</a>
</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/hero-dark.png">
  <img src="docs/media/hero-light.png" alt="A desktop with a Dock. A gray lop-eared rabbit called Pepa sits on the Dock next to two cats; two dogs and another rabbit are on the ground beside it.">
</picture>

Drop in a few photos of your animal, and Loppy draws a little one with the same colors and markings. It walks along the bottom of your
desktop, jumps onto the Dock, sits, sleeps, and comes when you call it. No photo at hand? Pick one of the ready kinds and make it yours.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/walk-dark.gif">
  <img src="docs/media/walk-light.gif" alt="Animation: Pepa hops onto the Dock and leaps over a sleeping dog, a tabby cat follows.">
</picture>

## What it does

- **Looks like yours.** Colors, markings and ears are read from your photos; for dogs Loppy also guesses the type. Everything can be
  tuned by hand.
- **More than one.** Up to six animals live on the desktop together, each with its own look, name, size and way of life.
- **Something to do with it.** Pet it, pick it up and put it down on the Dock, call it, feed it, throw it a ball or give it a treat.
- **A character of its own.** Dogs fetch and wag, cats watch the cursor and pounce, rabbits flop and leap for joy. They play with each
  other, get sleepy in the evening and stretch in the morning.
- **Dressed up.** Collars, scarves, bow ties and hats; a Santa hat in December.
- **Two ways to live.** *Immortal* is just company. In *Survival* it needs food and water, and it can die (and be brought back).
- **A quiet guest.** It lives behind your windows, and hides for password and payment prompts and for full screen.
- **Light.** Native Swift, no third-party code, well under 1 % of one CPU core for each animal on average. It stops when nobody can see it.
- **Goes with you.** Save your pet as a picture, or as a file for another Mac.
- **Private.** Photos are read on your Mac and never stored or sent.
- **English and Czech.**

## What it looks like

Nine types of dogs, four of cats, and rabbits. Each can have short, long or curly fur, upright or floppy ears, and five kinds of
markings in any colors.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/animals-dark.png">
  <img src="docs/media/animals-light.png" alt="Twenty animals: five rabbits, five cats and ten dogs, from a chihuahua to a Saint Bernard.">
</picture>

Some of us are rounder than others, so there are four builds:

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/builds-dark.png">
  <img src="docs/media/builds-light.png" alt="The same tabby cat four times: slim, medium, chubby and round.">
</picture>

What they do all day:

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/poses-dark.png">
  <img src="docs/media/poses-light.png" alt="Eight pictures: walking, hopping, sitting, lying down, sleeping, eating, being petted and stretching.">
</picture>

Play with it, or dress it up:

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/play-dark.png">
  <img src="docs/media/play-light.png" alt="Eight pictures: a dog and a cat with a ball, a rabbit with a carrot, a pug and a rabbit sniffing each other, a Santa hat, a scarf with a beanie, a party hat, and a rabbit lying flat.">
</picture>

### The app

Everything is behind the paw in the menu bar.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/add-dark.png">
    <img src="docs/media/add-light.png" width="66%" alt="The Add Pet window: nine types of dogs to choose from, a large preview, size and build.">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/menu-dark.png">
    <img src="docs/media/menu-light.png" width="31%" alt="The menu: food, water and health, Feed, Give Water, Call, Pause.">
  </picture>
</p>
<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/settings-dark.png">
    <img src="docs/media/settings-light.png" width="56%" alt="Settings: how lively the pet is, whether it walks in front of windows, Immortal or Survival.">
  </picture>
</p>

<sub>These pictures are drawn by the app itself, not recorded from a screen. `./build.sh && scripts/showcase.sh` makes them again.</sub>

## Install

You need **macOS 26 or later**. Loppy is built for Apple silicon and Intel; it has not been tested on an Intel Mac yet.

1. Download the latest `Loppy-v….dmg` from [Releases](https://github.com/filiphajduch420/Loppy/releases/latest).
2. Open it and drag **Loppy** onto **Applications**.
3. Open Loppy and [allow it](#macos-will-not-open-loppy) in System Settings, once.
4. A paw appears in the menu bar. Choose **Add Pet…**.

### macOS will not open Loppy

That is expected the first time. Loppy is free and not signed with a paid Apple Developer ID, so macOS cannot check who made it and
blocks it until you allow it yourself:

1. Open **Loppy** from Applications. macOS says that it was not opened. Click **Done**, not *Move to Trash*.
2. Open **System Settings → Privacy & Security** and scroll down to **Security**.
3. Next to the message about Loppy, click **Open Anyway**. The button is there for about an hour after step 1; if it is missing, open
   Loppy again.
4. Confirm with **Open Anyway** and your password or Touch ID.

You do this only once. Updates that Loppy installs itself do not need it.

<details>
<summary><b>Návod česky</b></summary>

1. Stáhněte si nejnovější soubor `Loppy-v….dmg` z [Releases](https://github.com/filiphajduch420/Loppy/releases/latest), otevřete ho a
   přetáhněte **Loppy** do složky **Aplikace**.
2. Otevřete Loppy. macOS napíše, že aplikaci neotevřel, protože není podepsaná placeným účtem Apple Developer. Klikněte na **Hotovo**,
   ne na *Přesunout do koše*.
3. Otevřete **Nastavení systému → Soukromí a zabezpečení** a sjeďte dolů k části **Zabezpečení**.
4. U zprávy o Loppy klikněte na **Přesto otevřít** a potvrďte to heslem nebo pomocí Touch ID. Stačí to udělat jednou.
5. V řádku nabídek se objeví tlapka. Zvolte **Přidat zvíře…**.

</details>

### Good to know

If you would rather not trust a download, [build it yourself](#build-from-source); it takes about a minute.

Loppy asks for the **Accessibility** permission only to learn exactly where the Dock is. Without it the position is estimated.

### Updates

Once a day Loppy asks GitHub for a new version, checks its signature and installs it while you are away. Both can be switched off in
Settings → About. macOS takes every version without an Apple Developer ID for a new app and forgets the Accessibility permission;
Loppy then tells you in its menu what to do. Copies built from source do not update themselves.

## Privacy

No account, no analytics, no server. Photos are read in memory on your Mac by Apple's Vision framework and are never stored or sent.
The only connection is the update check with GitHub. The details, including where your pet is saved and how to remove everything, are in
[PRIVACY.md](PRIVACY.md).

## Build from source

You need a Mac with macOS 26 and Xcode 26 or its Command Line Tools (`xcode-select --install`). There is nothing else to install.

```sh
git clone https://github.com/filiphajduch420/Loppy.git
cd Loppy
./build.sh              # makes build/Loppy.app
./build.sh --install    # also copies it to ~/Applications and starts it
```

## Contribute

Bug reports, ideas, translations, drawings and code are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md); how the app is built is
explained in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), and what has changed is in [CHANGELOG.md](CHANGELOG.md). Security problems
go [here](SECURITY.md), not into public issues.

## License and legal

Loppy is free software under the [MIT License](LICENSE) and comes without any warranty. It is a personal project, **not affiliated with
or endorsed by Apple Inc.** Apple, Mac, macOS and Xcode are trademarks of Apple Inc., registered in the U.S. and other countries and
regions. The names of breeds only say what a drawing resembles. The animal is a toy: how often it eats says nothing about how to care for
a real one.

Made by Filip Hajduch ([@filiphajduch420](https://github.com/filiphajduch420) · [filiphajduch.dev](https://filiphajduch.dev)).
