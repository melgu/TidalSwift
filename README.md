<img src="README.assets/Icon.png" alt="Icon" width="128">

# TidalSwift

Tidal Music Streaming Client for macOS, written in Swift

It supports all major features of the official Tidal app, including Hi-Res and Dolby Atmos, while adding additional ones, like New Releases, automatic Dark Mode, Downloads & Offline Playback – all while being only 1/10th the size of the official app.

The app is built on [TidalSwiftLib](https://github.com/melgu/TidalSwiftLib), my Swift library for the Tidal API.

> [!IMPORTANT]
>
> **New: TidalSwift for the terminal and for AI assistants** 🎉
>
> [TidalSwiftCLI](https://github.com/melgu/TidalSwiftCLI) brings the `tidal` command line tool: search, new releases of your favorite artists, playlists, favorites and downloads, right from the terminal. It also runs as an MCP server, so AI assistants can search your library, edit playlists or answer questions like "What's the latest album of my favorite artist?".
>
> **Now also on Linux** 🐧
>
> `tidal` and its MCP server run on Linux too, on x86_64 and ARM, with any distribution: install it with [Homebrew](https://docs.brew.sh/Homebrew-on-Linux) (`brew install melgu/tap/tidalswift-cli`) or download it from the [releases](https://github.com/melgu/TidalSwiftCLI/releases/latest). The app itself is macOS only for now.



## Download

The easiest way is [Homebrew](https://brew.sh), which also takes care of the steps below:

```sh
brew install --cask melgu/tap/tidalswift
```

Or download the latest version [here](https://github.com/melgu/TidalSwift/releases).
After downloading and unpacking the TidalSwift.zip, move the app to the Applications folder. Because the app is unsigned (I refuse to give current Apple money), you need to explicitly allow the app after the first start in the Privacy system settings. Alternatively, you can execute this:

```sh
xattr -d com.apple.quarantine /Applications/TidalSwift.app
```



## Impressions

### New Releases

Unlike the official Tidal app, TidalSwift can display new releases by your favorite artists.

![New Releases](README.assets/NewReleases.png)

### Offline

This is a big one. The official desktop app still doesn't support offline playback – and probably never will. This app does!

![Album View](README.assets/AlbumView.png)

### Downloads

It even goes a step further. You can download music to your hard drive and do with it whatever you want.

![My Downloads](README.assets/Downloads.png)

### My Mixes

![My Mixes](README.assets/MyMixes.png)

### Search

![Search](README.assets/Search.png)

### Favorites

![Playlists](README.assets/Playlists.png)

![Albums](README.assets/Albums.png)

![Tracks](README.assets/Tracks.png)

![Videos](README.assets/Videos.png)

![Artists](README.assets/Artists.png)

### Detail Views

![Album View](README.assets/AlbumView.png)

![Artist View](README.assets/ArtistView.png)

### Login

![Login](README.assets/Login.png)

### Live Lyrics

<img src="README.assets/Lyrics.png" alt="Lyrics" width="400">

### Credits

<img src="README.assets/Credits.png" alt="Credits" width="400">

### Dark Mode

TidalSwift obviously supports the macOS Dark Mode.

![Artist View (Dark Mode)](README.assets/ArtistView-DarkMode.png)

### Touch Bar

![Touch Bar](README.assets/TouchBar.png)



## Contributing

Please read the [contribution guidelines](CONTRIBUTING.md) before opening an issue or pull request. They include the policy on the use of AI.



## License

TidalSwift is licensed under the [GNU General Public License v3.0](LICENSE).
