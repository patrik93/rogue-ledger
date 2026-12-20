# RogueLedger 0.7.30 • WoW Forever

Extract [RogueLedger-0.7.30.zip](releases/RogueLedger-0.7.30.zip) into Forever's Interface/AddOns folder. The result should contain `Interface/AddOns/RogueLedger/RogueLedger.toc`. Restart the client after first installation and enable RogueLedger on a rogue. The manifest targets interface 16001. The minimap and ledger updates still need in-game verification.

See [How to publish RogueLedger on CurseForge](releases/PUBLISHING.md) for first-time setup, ZIP packaging, testing and updates.

For automated releases, add the `curseforge_api` Actions secret. The workflow uses CurseForge project `1877731` by default. You can override it with the `CURSEFORGE_PROJECT_ID` Actions variable. Push a version tag such as `v0.7.23`. The [Publish RogueLedger workflow](.github/workflows/publish-curseforge.yml) writes `0.7.23` into the TOC inside `RogueLedger-0.7.23.zip`, uploads it to CurseForge, then attaches the same ZIP to the GitHub Release. A manual run uses the committed TOC version to build a downloadable test ZIP. For a WoW Forever compatibility update, update `Interface` before pushing the new tag.

## Panel visibility

Always visible is the default. Right-click either hand header or type `/rledger minimap` to minimize the whole panel to the Instant Poison icon on the minimap. Left-click the icon to open or hide the panel. Hold the left mouse button and drag the icon around the rim. Release to save the position. Movement is available outside combat when unlocked. Use `/rledger lock` to toggle the lock. Shift-right-click the icon or type `/rledger always` to restore the always-visible panel.

In `/rledger options`, the left column contains poisons and stones. The right column contains reminders and **Panel visibility**. **Show panel on login and reload** defaults to on, including for existing minimap users. Uncheck it to start hidden. This enables the minimap icon so you can reopen the panel. Turning the icon off restores always-visible mode. Left-clicking the icon changes only the current session. Both preferences and the icon position are saved per rogue.

Confirmed income continues to count while hidden. Reopening refreshes the poisons and stock. Application remains available outside combat.

## Restock reminders

Open `/rledger options` and choose **Restock reminders**. Recent tracks poisons seen on either hand in the last seven days. The first upgrade uses your last remembered poisons as a starting point. **Visible** follows the panel filters. Gray checks in both automatic modes show which poisons are tracked. Choose **Manual** to edit your own list. Switching modes preserves those choices.

The default warning covers the six capitals. Allow about 10 seconds after arrival or 15 seconds after login, plus two location checks. Turn off **Capital cities only** to include other resting areas. Combat and death pause reminders. Drag the restock notification by its title. Drag either options page by its title or an empty area.

- A single 30-second list shows total bag quantities against your target (20). With **Count highest usable rank only** enabled, the reminder counts the first usable carried rank per poison or stone category. Yellow means five or fewer and red means two or fewer. Set individual low thresholds with the controls beside each poison. Reduce a threshold to Auto to use the shared value. The target is a shopping guide. A row clears above its low threshold.
- **Snooze** repeats the check after five minutes by default. **Dismiss this visit** silences reminders through reload and departure. Ignoring the list leaves the minimap warning in place when the icon is enabled. A new shortage can reopen the list. Leaving with critically low stock triggers one eight-second warning even during snooze.
- The minimap uses the more severe of the coating and stock warnings. Hover over the icon for quantities. Optional settings include sound, highest usable carried rank only, standard sharpening stones and weightstones. Elemental stones are excluded from stock counts.

**Flash Powder** appears once you know Vanish. **Blinding Powder** appears once you know Blind. Each has a separate checkbox at the bottom of Restock reminders, enabled by default when learned. Both use the shared stock thresholds and count carried powder in every poison tracking mode.

## Coating reminders

Click **X** on one banner to dismiss that coating for the indicated hand and weapon across reloads. Seeing that type applied again re-arms it. Drag **Move frame** above the top visible reminder to move the stack together outside combat. Both positions are saved per character. Use `/rledger lock` to toggle movement and `/rledger center` to reset the panel and alert positions.

Left-click the icon or text on an expiration banner marked **Reapply** to use the expired poison rank or stone tier on the named hand outside combat. This works even with the panel collapsed. Visibility filters do not change the item. The two Elemental Stone variants are equivalent. If the item runs out, the banner shows **Out of stock**. Choose another rank from the panel if needed.

Choose **Expiration banner duration** in `/rledger options`. The choices are 30s, 60s, **120s** (default), 300s and **Until reapply**. When both a poison and a stone are detected on a hand, each has its own expiration banner. Reapplying that effect clears its banner. Temporary mutes pause visible time. Changing the duration also affects banners still active.

**Highlight missing or expired coatings** starts enabled. After two bare readings on an eligible hand the header shows **Missing** in red and the minimap border turns red. If RogueLedger saw the coating disappear, it shows **Expired** even after the banner times out.

After login or reload, RogueLedger checks the last poison and stone observed on each hand for the same weapon item ID. Missing effects return as clickable **Reapply** banners with a fresh duration. Choose **Until reapply** to keep them visible. Smart suppression still applies.

If a bare hand has no matching history and missing warnings are enabled, **Apply** offers the first visible poison family with usable stock and, when stones are enabled, the strongest compatible usable stone. Check the displayed name before clicking. Suggestions become remembered coatings only after the game reports them applied.

If the timer shows `--:--` during an active coating, enable `/rledger debug`, then use `/rledger probe` to compare the inventory slot and weapon readings. The weapon list supplements the inventory slot so both active effects can be displayed. Toggle debug off again to clear the history.

Open `/rledger options` to configure visual reminders per hand. The timer and minimap border turn amber at five minutes or ten poison charges, then red at one minute or three charges. When alerts are active, the hand header also lights up and a red timer shows an exclamation mark. The minimap uses the more urgent hand. Collapsing the panel keeps reminders running.

When a tracked poison or stone disappears from the same equipped item, two consecutive bare readings trigger a RogueLedger banner with the hand, item name and in-game icon. Manual removal can look like expiration. Equipping an uncoated item or logging in with bare hands produces no expiration banner.

Fishing poles, empty slots and incompatible equipment are always ignored. Death or ghost form, mounting and resting mute reminders by default. Combat muting is optional. Suppression discards missed alerts. Timer colors stay visible while alerts are muted. Hover over the hand label or use `/rledger reminders` to see the timer and any mute reason for each hand. No sounds or automatic panel opening.

## Poison options

Right-click the minimap icon or enter `/rledger options` to open the settings window. All five poison families start visible. Each checkbox changes both hands immediately and is saved for this character. Hidden families still contribute to the active timer. Hide every icon for timers only, or use **All poisons** to restore the full set.

## Well Fed reminders

Open `/rledger options` to toggle **Well Fed (muted in cities)**. It starts enabled and shares the coating reminder settings for duration, missing effects and temporary mutes. The timer sits above the main panel and turns amber at five minutes and red at one minute. Capital cities mute the alert even if the Resting option is off. If the buff is still missing after leaving, the banner appears once the location settles.

Drag **Move frame** to move the reminder stack. Click **X** to dismiss the Well Fed alert until the addon sees the buff applied again.

To eat from RogueLedger, drag a food that grants Well Fed from your bags onto the **Food** icon in `/rledger options`. Click the food icon in the timer or reminder banner to eat it outside combat. The choice is saved per character. Drop another food on the options icon to replace it, or right-click the options icon to clear it.

## Weapon stones

An active sharpening stone or weightstone has a green outline on its matching button and an in-game icon beside its countdown. When both effects are active, the poison timer is on the left and the stone timer is on the right. Hover over the hand header for both names. The more urgent effect determines the header and minimap warning.

Open `/rledger options` and enable **Show sharpening stones and weightstones**. This option starts off. A gap separates compatible stones from the poisons on each row. Click a stone to apply it to that hand outside combat. Check the tooltip before replacing an active coating. The top number shows the bonus and the bottom number shows carried stock for that item.

**Only show the strongest usable stone** starts checked. The addon prefers the highest usable flat damage bonus in the bags for each hand. It falls back to Elemental Sharpening Stone for critical chance. Turn this option off to see all carried compatible tiers in descending order, including Elemental. Unusable tiers appear gray. If WoW confirms no compatible tier is usable, strongest mode keeps the highest matching tier visible in gray with clicks disabled. Stone buttons are limited to carried tiers. The active buff remains visible in the header even when its button is hidden or the last stone has been used. Bank items are excluded.

The catalog covers Rough, Coarse, Heavy, Solid and Dense stones plus the two Elemental item variants. Other specialized effects are left protected. The display and targeting still need testing in Forever.

## Apply a poison

The compact panel stacks Main hand above Off hand. Each hand has a timer and a row of native poison icons. From left to right the families are Instant, Deadly, Crippling, Mind-numbing and Wound.

1. Find the hand you want to coat.
2. Outside combat, left-click a colored poison icon below that hand label. The button uses the highest usable rank you carry and targets that weapon. Accept any standard WoW replacement prompt.
3. Check the timer above the icons. Hover the header for the active effect and remaining charges.

A green outline marks the active family. A gray icon stays visible when unavailable. Hover for the reason. The number on the icon counts the selected rank in your bags. The timer turns orange at five minutes or ten charges and red at one minute or three charges.

Shift-drag either hand header or the amount to move the combined panel. Holding modifier keys while clicking a poison prevents application.

## Pick Pocket

The right side of the panel shows lifetime coins under **Pocket Money**. **Recent** shows four pickups, newest at the top in green. Each row shows the collected coins and the item value in parentheses, for example **1c (+24c)**. The item value uses the NPC sell price per item and the collected stack size. The tooltip shows lifetime item value separately from coins. Box contents opened later are excluded.

Repeated success events for the same Pick Pocket cast are ignored. For 1.5 seconds after an automatic credit, a second macro press cannot count the same amount again without a verified different NPC. This can miss a genuine equal pickup if its source is unavailable. A verified different NPC can pay the same amount immediately. The tooltip also shows unconfirmed attempts since reload.

The per-character ledger saves `lifetimeCopper` for collected coin, `lifetimeVendorCopper` for collected item vendor value, and up to four pickup amounts in `recentCopper` and `recentVendorCopper`. Item identifiers, links, stack sizes, and NPC identifiers are used only while matching or valuing the pickup.

The ledger checks a living target or mouseover NPC. After Pick Pocket succeeds, a verified coin amount counts when that slot clears and the window closes, even without a separate chat receipt. When the game maps the exact coin source to a target, mouseover, or nameplate, the ledger can verify the living NPC through that mapping and retry the check at collection or close. It preserves an earlier open pickup during repeated presses. If unrelated loot is already open when you cast, the ledger waits for a fresh coin slot and ignores receipts from the older window.

After a successful Pick Pocket cast that began with no loot open, a fresh creature coin slot can count immediately if you are still stealthed when the game confirms collection. The ledger can use a cleared coin slot, an exact personal receipt, or an exact short-lived balance change. When no verified slot is available, a personal money receipt also qualifies if Pick Pocket was sent while stealthed, succeeded and the receipt arrived within 1.5 seconds after success. A known conflicting source, multiple coin slots or a mismatched amount blocks credit. An unrelated source-free pickup in this short window can still be counted incorrectly.

When Forever restricts loot or NPC details, a personal receipt or a collected coin slot can appear for manual review after a successful Pick Pocket. If the slot-clear event is missing, a readable creature coin offer can still reach review when it exactly matches a short-lived balance change. A group-share receipt can also appear for review if the cast produced a loot event and the slot could not be verified. Left-click to add a confirmed pickup to Recent or right-click to skip. If you saw the amount but the ledger missed it, enter it in copper with `/rledger record 125` for 1 silver and 25 copper.

## Commands

| Command | Effect |
|---|---|
| `/rledger` | List available commands and short descriptions |
| `/rledger record <copper>` | Record a confirmed Pick Pocket pickup the ledger missed |
| `/rledger status` | Show module status and saved copper locally |
| `/rledger options` | Open or close RogueLedger settings |
| `/rledger stones` | Check recognized bag stock, usability, hand types and matching icon counts locally. No debug mode required. |
| `/rledger minimap` | Minimize to the minimap icon |
| `/rledger always` | Restore the always-visible panel |
| `/rledger poisons` | Toggle the weapon panel and poison module |
| `/rledger money` | Hide or show the strip while tracking continues |
| `/rledger ledger` | Stop or restart tracking without resetting the total |
| `/rledger lock` | Toggle dragging |
| `/rledger center` | Reset the saved panel and reminder positions |
| `/rledger reminders` | Show coating timers and reminder status |
| `/rledger check` | Run the synthetic ledger self-test without changing income |
| `/rledger debug` | Toggle temporary diagnostics. Turning off clears history. |
| `/rledger probe` | Sample both temporary enchants while diagnostics are on |
| `/rledger debug show` | Display the latest ten sanitized entries locally |
| `/rledger debug clear` | Empty the in-memory history |

## Verification

- Check a bare main hand, then a bare off hand with a different poison. Each click should start application to exactly one weapon. A loose targeting cursor or a need to open the character panel is a failed test. Verify replacement, cancellation, combat, a weapon swap and a depleted stack.
- Run `/rledger check` and compare the total before and after a pickup with auto-loot on and off. Check an untouched pocket, a failed cast and a subsequent corpse separately. If the total stays at zero, enable `/rledger debug` before one pickup, run `/rledger status` and `/rledger debug show`, then turn debugging off. Confirm that hiding the strip preserves tracking and that a reload preserves totals.
- For local development, run `Tests/Privacy.ps1` from PowerShell. With an available Lua 5.1 interpreter, run each of `Tests/Foundation.lua`, `Tests/Poisons.lua`, `Tests/Actions.lua`, `Tests/Minimap.lua`, `Tests/Options.lua`, `Tests/Reminders.lua` and `Tests/Ledger.lua` separately from the project root. They use synthetic inputs. The button tests inspect attributes and cannot simulate Blizzard's protected action handling.
- On Linux, run `bash Tests/Release.sh` to test ZIP contents, tag validation, and both publishing paths with simulated responses. GitHub Actions runs the same shell tests before packaging.

See the [implementation tracker](RogueLedger-plan.md) for outstanding client checks and the saved field allowlist.
