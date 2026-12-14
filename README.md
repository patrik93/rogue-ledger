# RogueLedger 0.5.1 • WoW Forever development build

Extract [RogueLedger-0.5.1-dev.zip](RogueLedger-0.5.1-dev.zip) into Forever's Interface/AddOns folder. The result should contain `Interface/AddOns/RogueLedger/RogueLedger.toc`. Restart the client after first installation and enable RogueLedger on a rogue. The manifest targets interface 16001. The minimap and ledger updates still need in-game verification.

## Panel visibility

Always visible is the default. Right-click either hand header or type `/rledger minimap` to minimize the whole panel to the Instant Poison icon on the minimap. Left-click the icon to open or hide the panel. Hold the left mouse button and drag the icon around the rim. Release to save the position. Movement is available outside combat when unlocked. Use `/rledger lock` to toggle the lock. Shift-right-click the icon or type `/rledger always` to restore the always-visible panel.

Minimap mode starts collapsed at login and after a reload. The mode and icon position are saved per rogue. Confirmed income continues to count while hidden. Reopening refreshes the poisons and stock. Application remains available outside combat.

## Poison options

Right-click the minimap icon or enter `/rledger options` to open the settings window. All five poison families start visible. Each checkbox changes both hands immediately and is saved for this character. Hidden families still contribute to the active timer. Hide every icon for timers only, or use **All poisons** to restore the full set.

## Weapon stones

Open `/rledger options` and enable **Show sharpening stones and weightstones**. This option starts off. A gap separates compatible stones from the poisons on each row. Click a stone to apply it to that hand outside combat. Check the tooltip before replacing an active coating. The top number shows the bonus and the bottom number shows carried stock for that item.

**Only show the strongest usable stone** starts checked. The addon prefers the highest usable flat damage bonus in the bags for each hand. It falls back to Elemental Sharpening Stone for critical chance. Turn this option off to see all carried compatible tiers in descending order, including Elemental. Unusable tiers appear gray. If WoW confirms no compatible tier is usable, strongest mode keeps the highest matching tier visible in gray with clicks disabled. No stone icons appear if the bags have none for that hand. Bank items are excluded.

The catalog covers Rough, Coarse, Heavy, Solid and Dense stones plus the two Elemental item variants. Other specialized effects are left protected. The display and targeting still need testing in Forever.

## Apply a poison

The compact panel stacks Main hand above Off hand. Each hand has a timer and a row of native poison icons. From left to right the families are Instant, Deadly, Crippling, Mind-numbing and Wound.

1. Find the hand you want to coat.
2. Outside combat, left-click a colored poison icon below that hand label. The button uses the highest usable rank you carry and targets that weapon. Accept any standard WoW replacement prompt.
3. Check the timer above the icons. Hover the header for the active effect and remaining charges.

A green outline marks the active family. A gray icon stays visible when unavailable. Hover for the reason. The number on the icon counts the selected rank in your bags. The timer turns orange at five minutes or ten charges and red at one minute or three charges.

The right side shows the lifetime total under the Pick Pocket icon. Shift-drag either hand header or the amount to move the combined panel. Holding modifier keys while clicking a poison prevents application.

## Pick Pocket

The coin strip tracks confirmed direct income for this character since installation. Hover to see the last pickup and unconfirmed attempts since reload. The total excludes item value, ordinary loot and later box contents.

The ledger checks a living target or mouseover NPC. After Pick Pocket succeeds, a verified coin amount counts when that slot clears and the window closes, even without a separate chat receipt. After a macro changes targets it can also verify the coin source through a live nameplate. It preserves an earlier open pickup during repeated presses. If a successful cast produces a personal money receipt with no verified source, the visible strip offers the amount for review. Left-click to confirm Pick Pocket income or right-click to skip. Only the latest unresolved prompt is shown. Unconfirmed receipts never enter saved totals. Rapid kills, conflicting sources and unsupported localized receipt formats can still cause missed pickups.

## Commands

| Command | Effect |
|---|---|
| `/rledger` | Show module status and saved copper locally |
| /rledger options | Choose poison and stone visibility |
| `/rledger stones` | Check recognized bag stock, usability, hand types and matching icon counts locally. No debug mode required. |
| `/rledger minimap` | Minimize to the minimap icon |
| `/rledger always` | Restore the always-visible panel |
| `/rledger poisons` | Toggle the weapon panel and poison module |
| `/rledger money` | Hide or show the strip while tracking continues |
| `/rledger ledger` | Stop or restart tracking without resetting the total |
| `/rledger lock` | Toggle dragging |
| `/rledger center` | Reset the panel position only |
| `/rledger check` | Run the synthetic ledger self-test without changing income |
| `/rledger debug` | Toggle temporary diagnostics. Turning off clears history. |
| `/rledger probe` | Sample both temporary enchants while diagnostics are on |
| `/rledger debug show` | Display the latest ten sanitized entries locally |
| `/rledger debug clear` | Empty the in-memory history |

## Verification

- Check a bare main hand, then a bare off hand with a different poison. Each click should start application to exactly one weapon. A loose targeting cursor or a need to open the character panel is a failed test. Verify replacement, cancellation, combat, a weapon swap and a depleted stack.
- Run `/rledger check` and compare the total before and after a pickup with auto-loot on and off. Check an untouched pocket, a failed cast and a subsequent corpse separately. If the total stays at zero, enable /rledger debug before one pickup, run /rledger and /rledger debug show, then turn debugging off. Confirm that hiding the strip preserves tracking and that a reload preserves totals.
- For development, run `Tests/Privacy.ps1` from PowerShell. With an available Lua 5.1 interpreter, run each of `Tests/Foundation.lua`, `Tests/Poisons.lua`, `Tests/Actions.lua`, `Tests/Minimap.lua`, `Tests/Options.lua` and `Tests/Ledger.lua` separately from the project root. They use synthetic inputs. The button tests inspect attributes and cannot simulate Blizzard's protected action handling.

See the [implementation tracker](RogueLedger-plan.md) for outstanding client checks and the saved field allowlist.
