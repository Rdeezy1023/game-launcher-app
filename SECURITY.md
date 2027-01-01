# Security policy

## Supported versions

Only the latest release gets security fixes. Please update before reporting a problem.

| Version | Supported |
|---|---|
| 1.9 (Game Launcher) | Yes |
| 1.8.1 and earlier (1.7 and earlier were released as Test Interface) | No |

## Reporting a vulnerability

**Please don't report security problems in a public issue.** Issues are visible to everyone, so a public report could put other users at risk before there's a fix.

Instead:

1. [Open a new issue](https://github.com/Rdeezy1023/game-launcher-app/issues/new/choose) titled **"Security report"** that says only that you've found a security problem and which part of the app it's in (for example "profiles" or "cover downloads"). **Don't include any details of the problem.**
2. The maintainer will reply in the issue to arrange a private way for you to send the details.

When you send the details, please include:

- The **app version** (Settings › Application) and **Windows version**.
- **What the problem is** and what someone could do with it.
- **Steps to reproduce it**, or a proof of concept.
- Any **logs or screenshots** that help. Remove personal details first, such as your Windows user name in folder paths, and never send passwords or your `Profiles` folder.

## What to expect

- Your report will be read and you'll get a reply. This is a spare-time project, so it may take a little while.
- If the problem is confirmed, it'll be fixed in a new release, and the release notes will mention the fix once it's out. You'll be credited if you'd like to be.
- Please give a reasonable amount of time for a fix before sharing details publicly.

## Scope

**In scope:** the app itself, meaning `GameLauncher.exe`, the scripts it's built from and `Build\Build.ps1`. For example:

- Something that makes the app run code or programs it shouldn't.
- Another program or user being able to read or change a profile's data in a way the app is supposed to prevent.
- Covers or other downloads being fetched from, or sent to, places other than those listed under **Privacy and security** in the [README](README.md#privacy-and-security).

**Not security problems** (these are known and described in the README):

- A profile password is a lock on the app, not encryption. Anyone with access to your Windows account can open the files in your data folder.
- A password-protected profile that stays signed in can be opened by anyone using the app until you use **Switch profile**.
- Windows shows "Windows protected your PC" because the app isn't code-signed.

**Report elsewhere:** problems in Steam, Epic Games, the EA app, Battle.net, Xbox, Rockstar Games, Battlestate Games, the RSI Launcher or Windows itself belong with those companies.

## Staying safe

Only download the app from this repository's [Releases page](https://github.com/Rdeezy1023/game-launcher-app/releases). Copies from anywhere else may have been changed.
