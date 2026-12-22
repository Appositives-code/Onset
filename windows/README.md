# Onset for Windows

An early version of Onset, written separately for Windows 10 (version 2004) or later. The Mac app uses parts of macOS that Windows doesn't have, so the two share a design and no code.

It has an island at the top of the main screen with music controls, a calendar, a file shelf, clipboard history, a timer with focus rounds, system readings and quick tools. It also has an app launcher, a picture converter and appearance settings. Sound and video can be converted if FFmpeg is installed.

Build it with the [.NET 10 SDK](https://dotnet.microsoft.com/download):

```sh
dotnet run --project windows
```

`Onset.exe --self-test <folder>` runs every check and saves pictures of each screen. It changes a few settings on the PC while it runs and puts them back.
