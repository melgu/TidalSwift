# Stale View State

Several views copied offline or favorite state into `@State` once, in `.task` or `.onAppear`, and never updated it. Found October 2026 by reading the code. All known cases are fixed; this explains why views should read such state directly.

## Background

Two things make a one-time copy go stale:

1. **Context menus are built from the view's first render.** On macOS, a `.contextMenu` doesn't rebuild when `@State` changes, so a value loaded in `.task` always arrives too late and the menu shows the default.
2. **Rows and grid items are kept when the view refreshes.** `viewState.refreshCurrentView()` reloads the data, but items with the same ID keep their identity, so `.task(id:)` doesn't run again.

## Fixed cases

Fixed by reading the observable `OfflineDB` directly in a computed property: the offline state of albums and playlists in their context menus, grid items and detail views. Videos did it that way from the start. Changing the offline state therefore doesn't refresh the current view, and the Offline views refresh themselves when their content changes.

The offline state of tracks is fixed as well. For tracks, offline means the file is downloaded, so the rows read `Offline.isTrackOffline(track:)`, which uses an observable set of downloaded track IDs the sync keeps up to date. This replaced refreshing the whole current view after every download, which didn't update the rows anyway.

Favorites had the same problem in the detail views, `TrackList` and every context menu. They now read the observable `FavoritesState`, which holds the IDs of all favorites.

## Not affected

- `EditPlaylistView` reads the offline state once when the sheet opens, which is correct for a sheet.
- `CreditsView`, `ArtistBioView` and `AccountInfoView` load their content once by design.
