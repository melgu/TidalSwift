# Contributing

Thank you for your interest in contributing to TidalSwift! Good bug reports help just as much as code.

The technical conventions, like the project structure, the coding style and how to build, are in [AGENTS.md](AGENTS.md). They apply to people and AI agents alike.

## AI Policy

You may use AI tools for contributions, under these conditions:

- **Disclose it.** Say in the issue or pull request that you used AI, and for what.
- **Own it.** You have to understand the change and be able to explain it in your own words. When I ask a question, the answer should come from you, not from a chat window.
- **Keep a human in the loop.** Don't let agents open issues or pull requests or post comments without reviewing the output yourself first.
- **Test it yourself.** Try the change in the running app with a real Tidal account. That it compiles, or that an agent says it works, isn't enough.

I may close contributions that don't meet these conditions without a detailed review.

## Issues

For a bug, describe what you did, what happened and what you expected, along with the versions of TidalSwift and macOS. If it affects certain content, add a Tidal link to an example. For a performance problem, say how much data is involved, e.g. the number of favorites.

Never post tokens or other account data.

## Before You Start

Open an issue and agree on the approach with me before you write code for anything beyond a small fix. That way, you don't put work into something that I solve differently or don't want to add.

Changes to the Tidal API, the models or downloads belong in [TidalSwiftLib](https://github.com/melgu/TidalSwiftLib), and changes to the command line tool in [TidalSwiftCLI](https://github.com/melgu/TidalSwiftCLI). If a topic affects several repos, open the issue in the one it affects most: TidalSwiftLib if it's mainly about the API, TidalSwift if it's mainly about the app's user experience.

## Pull Requests

- Keep a pull request to one topic, and mention everything it changes in the description.
- Describe the problem and its cause, not only the solution. Link the issue if there is one.
- Say what you tested and how, and what you couldn't test.
- Add screenshots or a recording for changes to the user interface.
- The app has to compile for macOS, iOS and visionOS.
