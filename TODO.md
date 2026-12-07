# TODO

Open bugs and ideas. Moved from the comment block that used to sit at the top of
`lua/autorun/outfitter.lua`. Items that have since been implemented were dropped.

## Test addons from the old notes

Workshop items named in the old autorun comment that still exist (checked Dec 2026).
191146401 (rejected for `noattachments`) and 164449803 (rejected for "hip") have been
removed from the Workshop.

- [187243854](https://steamcommunity.com/sharedfiles/filedetails/?id=187243854): Sonic Player Models V3 and V2 RePack (104 MB).
  Old note: "GOING THROUGH WITHOUT REJECT", listed under bugs and repeated as a TODO.
  The Dec 2026 scan accepted all 14 of its models and rejected none. Several models
  reference textures the pack doesn't ship (`pohn_t`, `sonic_t128`, `Sonic_eyes`,
  `W_IRifle`). Check whether any model should have been rejected.
- [2242241647](https://steamcommunity.com/sharedfiles/filedetails/?id=2242241647): ENA [Joel G] Playermodel (35 MB).
  Old note: `GMAPlayerModels Disagreement` error on `models/player/ena/ch/ena_carm.mdl`
  (in `ena_pm13_2.gma` and `ena_pm7.gma`). That error message no longer exists in the
  code. The scan found 13 player models, 1 hands model and 24 rejected models (props,
  arms). `ena_carm.mdl` and `ena_d_carm.mdl` are rejected as "not recognised as a player
  model", which is a good test of the rejected list.
- [1367741116](https://steamcommunity.com/sharedfiles/filedetails/?id=1367741116): Mania's P.M. Duo! (0.1 MB, the models come
  from its dependencies).
  Old note: "ragdoll lags to hell" (partially fixed), plus the `OnDeathRagdollCreated`
  enforce call lagging. Test by dying while wearing it.
- [471628201](https://steamcommunity.com/sharedfiles/filedetails/?id=471628201): Fox Playermodel (2018 Edition) (4 MB).
  Old note: "BodyGroups testing". Bodygroups are implemented now; still the go-to
  addon for checking the bodygroup editors in both GUIs.
- [2806932615](https://steamcommunity.com/sharedfiles/filedetails/?id=2806932615): Yennsee 'Malarbith' Miller v6 [NSFW] (280 MB).
  Old note: "NSFW test crashes (huge addon, crashes outside outfitter?)". Over the
  default size limit, NSFW-titled (tests the `nsfw` filter), and 3 clothing models are
  rejected for missing eye attachments. The bot scan skipped it because of the crash.

## HTTP outfits

- This player uses an HTTP GMA, you need to allow this manually (one time request).
- Allow HTTP only for friends.
- Allow any HTTP URL for friends only.

## Download inhibiting

- **Relative motion suppression** (new convar): don't start downloading an outfit for a
  player until they have stayed close to you for long enough. Use *relative* motion, so
  it doesn't matter who is moving, where, or whether either of you is in a vehicle. A
  player moving away from you, or past you fast, never triggers a download.
- **High speed mode** (new mode): moving around inhibits downloading, and so does holding
  any weapon, or maybe the camera.
  - Override: if the model is already loaded in memory it's fine to set it, even if
    it isn't set on that player yet.
  - Related: the existing high performance mode (`IsHighPerf()` / `SetHighPerf()` in
    `cl_util.lua`, checked in `OnPlayerVisible` in `net.lua`) blocks enforcing too. It
    should only stop downloads and still allow enforcing models that are already
    mounted.
- Interlock downloads so they don't all run at once: at least never more than 2
  downloads at a time, and do LZMA decompression as its own step.

## Server-side player models

- **Reverse outfitter** (option): when a player's server-side player model doesn't exist
  for you, show them as Kleiner instead of an error model. Fixes people who wear PAC
  models when you have blocked PAC models or PAC altogether.
- **Server-side outfit model** (option, related): have the server set the player's model
  to the outfit's mdl, even though it doesn't exist on the server, instead of keeping
  the gamemode's model. Clients that have the outfit mounted then see it without the
  client-side model override hacks (`EnforceModel`, `cl_hacks.lua`).

## Research

- Check whether [3796480235](https://steamcommunity.com/sharedfiles/filedetails/?id=3796480235)
  ("Optimized Outfitter: Multiplayer Playermodels + New UI", an Outfitter re-upload,
  updated 2026-09-07) has changes worth taking. It claims fixed multiplayer issues,
  better DarkRP compatibility, less processing overhead and a new UI.
- Check [3606816117](https://steamcommunity.com/sharedfiles/filedetails/?id=3606816117)
  ("Outfitter Patcher", updated 2025-11-17). It patches Outfitter to load hands for
  models the default hands rules miss; its rules may belong in Outfitter itself. Its
  comments list models that still don't work.

## Bugs

- Verify 187243854 goes through without any rejects (see above).
- 1367741116 ragdoll lags a lot (partially fixed).
- The `OnDeathRagdollCreated` enforce call lags a lot, but without it the ragdoll doesn't
  get the applied force (partially fixed).
- Worldmodel vanishing: a PAC bug or an Outfitter one?
- NSFW test addon 2806932615 crashes (see above).
- After a map change, models can look valid but turn into errors; `OBBMins` on the player
  is invalid.

## Safety

- Prevent Workshop addons from overriding resources (crashes, trolling). Possibly a
  database of player, Workshop addon and model.
- Parse mdl files further to prevent easy crashes.
- Strict mode?
- Whitelist mode for competitive servers.

## Features

- Do nothing for spectators wearing `models/player.mdl`.
- Wear any prop from any mounted game instead of a Workshop addon.
- Clone someone's outfit when `sv_allowcslua` is on or the player allows cloning.
- Share which outfits you can see: a `NTagVisState = 'of_s'` net var on the local player
  holding a bitmap of which `EntIndex()` has its outfit visible, updated every 5 seconds.
- Multiple Workshop addons in a single outfit (a separate Workshop mounter).
- Custom skins from a jpg?
- Notes: `ent:SnatchModelInstance()`, `"hl2mp_ragdoll"`.

## TTT

- Spectators should force the local player's hands.
- `TTTFIX` may be crashing people.
- PAC may be overriding the model client-side too; add exponential backoff.

## Sounds and notifications

More of them. Candidates:

- `npc/vort/claw_swing1.wav`
- `npc/scanner/scanner_scan1.wav`, `npc/scanner/scanner_scan2.wav`
- `common/warning.wav`, `buttons/button2.wav`, `ui/buttonclick.wav`
- `ui/system_message_alert.wav` ("BEP BEP BEP")
- `items/suitchargeok1.wav`, `items/suitchargeno1.wav`
- "Great Scott": `vo/trainyard/kl_morewarn01.wav`
