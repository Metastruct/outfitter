# Outfitter: Multiplayer player models

Now you can wear workshop playermodels also in multiplayer! (*Yes, others will also see what you wear, usually!*)

---

You can test the addon on [Meta Construct](http://metastruct.github.io) servers.

### Download

 - [**Steam Workshop**](http://steamcommunity.com/sharedfiles/filedetails/?id=882463775)
 - [**Git repo (amalgamation branch)**](https://github.com/Metastruct/outfitter/tree/amalgamation)


### Known working gamemodes
- [x] Sandbox
- [x] Base
- [X] TTT2 (partial, model changing can still break things)
- [ ] Prophunt (do not use, outfitter can be disabled!)
- [ ] Jazztronauts (partial)


### How to use?

![how to use](http://i.imgur.com/BCuhbp1.png "outfitter opens from context menu")

Right-click a model in the model list (both the new and the legacy window) to see and copy its
exact path, the Workshop ID and model details: textures (missing ones marked), texture folders,
skins, bodygroups, bones, attachments, animations, face flexes, file size and internal name.
"Copy all details" puts everything on the clipboard for bug reports. This works before the model
is mounted, too, by reading it straight from the downloaded addon.

Models in the addon that can't be worn (hands, weapon and prop models, animation files, or models
failing a check) are listed under the usable ones, greyed out in red, up to 30 of them. Hover or
right-click one to see why it was rejected.

The Workshop browser hides items over your `outfitter_maxsize`. If you have raised it above the
default 70 MB, items over 70 MB get an orange size badge and a warning in their quick view: most
players keep the default limit and won't download (or see) those outfits. The settings tab shows the
default under the download size slider.

### Screenshots

![](http://i.imgur.com/hFsWKi4.png)

![](http://i.imgur.com/z8T362B.png)

## HTTP URL Feature

Outfitter now supports downloading outfits directly from HTTP URLs in addition to Steam Workshop. Just paste the URL to your .gma file to the URL field in outfitter GUI!

**Supported URL providers** (auto-transformed to direct-download links):
- Dropbox (`dl.dropbox.com`, `www.dropbox.com`)
- Google Drive (`drive.google.com`)
- GitLab (`gitlab.com`)
- OneDrive (`onedrive.live.com`)
- GitHub (`github.com` blob → raw)

Whose HTTP outfits get downloaded is set with `outfitter_allow_http`, or in the settings under
"Links from outside the workshop":

- **Everyone** (default)
- **Friends only**
- **Manual**: nothing is downloaded by itself. Hold C, right-click a player and pick
  Outfitter → "Download outfit from ...". This also works for non-friends in friends only mode.

Only sites on the [gurl](https://github.com/Metastruct/gurl) allowlist are used, also for manual
downloads, unless `outfitter_allow_unsafe_http` is on. URLs you enter yourself always work for you.

GMA files are not compressed, so the URL can also point to an LZMA-compressed one, which Outfitter
unpacks after downloading. Outfits often shrink to less than half. To make one, put your .gma in
`garrysmod/data` and use "Compress a GMA for sharing" in the settings (or `outfitter_compress <file>`),
then upload the file from `garrysmod/data/outfitter_compressed`. The unpacked size also has to fit in
`outfitter_maxsize`. Players with an older Outfitter can't load compressed outfits.

Files compressed with other tools work if they are in the `.lzma` format (not `.xz` or `.7z`) and have
the unpacked size in the header, which `xz --format=lzma` leaves out.

Before the first automatic HTTP download ever, a notice on the HUD counts down from 15 seconds.
Pressing ESC during it switches to manual. The countdown only runs while you are playing: it pauses
when the game is not focused, the menu is open, or there has been no input for 5 seconds.


## Amalgamation Build

The amalgamation is a CI build process that bundles Outfitter with all its external Lua dependencies into a single self-contained branch (`amalgamation`).


## ConVars

### Client

| ConVar | Default | Description |
|--------|---------|-------------|
| `outfitter_enabled` | `1` | Toggle outfit showing on/off |
| `outfitter_download_notifications` | `0` | Show download progress notifications |
| `outfitter_fix_error_players` | `1` | Fix error player models |
| `outfitter_sounds` | `1` | Play informational sounds |
| `outfitter_hands` | `1` | Guess hands for playermodels |
| `outfitter_animfix_oldmethod` | `0` | Use fullupdate for local player animations (legacy fix) |
| `outfitter_distance_mode` | `-1` | Distance mode: -1=server preference, 0=force disable, 1=force enable |
| `outfitter_distance` | `2047` | Max distance (in units) for outfit downloads |
| `outfitter_nohighperf` | `0` | Disable high performance mode |
| `outfitter_use_autoblacklist` | `0` | Auto-blacklist outfits that crash you |
| `outfitter_allow_dependencies` | `1` | Mount selected workshop dependencies with outfits |
| `outfitter_extra_safe_downloading` | `0` | Extra safe / paranoid download mode |
| `nsfw` | `1` | Allow NSFW content (Steam text filter can still block) |
| `outfitter_download_strip_lua` | `1` | Strip Lua files from downloaded GMAs (exploit protection) |
| `outfitter_allow_http` | `1` | Whose outfits to download from [outside the Workshop](#http-url-feature): `0` = manual, `1` = everyone, `2` = friends only |
| `outfitter_allow_unsafe_http` | `0` | Load outfits from untrusted URLs (may leak IP) |
| `outfitter_unsafe` | `0` | Remove some outfit checks (not saved, for self only) |
| `outfitter_friendsonly` | `0` | Block outfits from non-friends |
| `outfitter_failsafe` | `0` | Ticked automatically if crash detected after applying outfit |
| `outfitter_maxsize` | `70` | Max download size (MB) for an outfit + selected dependencies |
| `outfitter_gui_focusdim` | `0` | Dim GUI when mouse leaves the window |
| `outfitter_gui_legacy` | `0` | Open the old Outfitter window instead of the new one (also in both GUIs' settings) |
| `outfitter_player_menu` | `1` | Show a menu item on each player to open their outfit workshop page |
| `outfitter_disable_decompress_helper` | `1` | Disable external decompression helper |
| `outfitter_dbg` | `0` | Print debug info to console |
| `outfitter_dbg_tosv` | `0` | Send debug messages to server console |
| `outfitter_dbg_test_noserver` | `0` | `1` = ignore outfits the server networks for you (old behaviour, see [Outfits set by the server](#outfits-set-by-the-server)) |

### Server

| ConVar | Default | Flags | Description |
|--------|---------|-------|-------------|
| `_outfitter_version` | `0.11.0` | `FCVAR_NOTIFY` | Outfitter version number |
| `outfitter_sv_distance` | `1` | `FCVAR_REPLICATED, FCVAR_ARCHIVE, FCVAR_NOTIFY` | Server-side distance check suggestion |
| `outfitter_dbg` | `1` | | Server debug level |
| `outfitter_dbg_tosv` | `0` | | Debug messages to server console |

### Commands

| Command | Description |
|---------|-------------|
| `outfitter` / `outfitter_cmd` | Chat-style command: `!outfitter <id/url>`, `apply`, `cancel`, etc. |
| `outfitter_open` | Open the outfit selection GUI (`outfitter_gui_legacy` picks which one) |
| `outfitter_clear` | Remove your outfit, also `outfitter_reset` and `outfitter_cancel` |
| `outfitter_about` | Open about/credits dialog |
| `outfitter_blacklist_clear` | Clear the crash blacklist |
| `outfitter_blacklist_dump` | Dump the crash blacklist |
| `outfitter_bodygroups_list` | List bodygroups for current/specified model |
| `outfitter_bodygroups_set` | Set bodygroups (e.g. `HeadAttachment=0,Backpack=2`) |
| `outfitter_skin_set` | Set skin number |
| `outfitter_compress` | Make a compressed copy of a .gma in `garrysmod/data` for [sharing it by URL](#http-url-feature) |
| `outfitter_camera_toggle` | Toggle thirdperson camera |
| `outfitter_testmode` | (Admin) Spawn bots with test outfits |
| `outfitter_status` | Each player's outfit. Client: worn / loading / error / rejected / dormant / too far, with the reason, visible players first, then by distance. Server console (or admins): what each player has networked, players with an outfit first, then by user ID |
| `outfitter_dump` | `outfitter_status` with per-player details (original model, skin, bodygroups, load state), plus the crash blacklist, autowear, blocklist and history |

### Outfits set by the server

Your own outfit is normally chosen on your client and networked to everyone else. If the server
(or an addon on it) networks a different outfit for you, for example with
`outfitter.SHNetworkOutfit(ply, mdl, wsid)`, your client now wears it too and the GUI shows it.
Before, only other players saw it and you kept your own.

Echoes of outfits your client sent in the last 30 seconds are ignored, so several outfits in
transit at once can't override a newer local choice.

To keep the old behaviour:

 - set `outfitter_dbg_test_noserver 1` on the client, or
 - return `false` from the client-side `OutfitterFromServer` hook:

```lua
-- ply is LocalPlayer(); mdl/download_info are nil when the server clears the outfit
hook.Add("OutfitterFromServer", "my_addon", function(ply, mdl, download_info, dependency_manifest)
	return false -- keep the outfit chosen on this client
end)
```

### Questions / Support / Troubleshooting

 - [https://github.com/Metastruct/outfitter/issues](https://github.com/Metastruct/outfitter/issues)


### Development

See [DEVELOPERS.md](DEVELOPERS.md) for dependencies and mount flow.

### Credits

 - [Meta Construct](http://metastruct.net)
 - See ingame about dialog
 
### License

The addon and all contributions to it are licensed to Meta Construct for use as seen fit (including selling [under a more permissive license](https://creativecommons.org/licenses/by-nd/4.0/)) to ensure further development (including relicensing the whole addon and all contributions under a more permissive license such as [AGPL/MIT](https://choosealicense.com/) in the future). Meta Construct may also transfer (not duplicate) its rights.

The addon is licensed under [Creative Commons Attribution-NonCommercial-NoDerivatives 4.0 International Public License]( https://creativecommons.org/licenses/by-nc-nd/4.0/).


### Contributing

By committing you put your code under the license above.

Alternatively, declare your contributions under [Unlicense](http://unlicense.org). We will attempt to honor attribution the best we can.
