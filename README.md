# Trade Revival Buyer

A Windows helper for the Roblox game Trade Revival. It reads the screen and uses the mouse and keyboard, and doesn't modify the game. In-game credits only.

**Same download for desktop and laptop:** it adjusts to the screen by itself.

## Install

1. Open **Releases**, download `TradeRevivalBuyer.zip`, then right-click it > **Extract All**.
2. Install Roblox from roblox.com (not the Microsoft Store version) and the Discord app.
3. Open Discord on #item-drops, and Trade Revival maximized with the blue menu and News Feed showing.
4. Run `0 Check this PC`, then `1 Rehearse` once (buys nothing), then `2 Start`.

Needs Windows 10 or 11. Run it on **one PC at a time**: Roblox disconnects an account that joins twice.

## What it does

- Buys new drops from the News Feed, the catalog (All Items and Sword Skins) and Discord announcements. Never sold-out or old items.
- If it cannot read the price or your credits, it tries to buy 1 anyway.
- Buys the most allowed at once by typing the amount. If the game glitches on that, it buys single copies fast instead.
- Buys resale listings well below their usual price, and a few rising items, within daily limits.
- Leaves items alone that only just started reselling (`ResaleWaitDays`, 3 days), because those prices usually fall fast.
- Before paying a reseller, it checks the item and price in the game's confirm box and cancels if either is wrong.
- Grabs anything listed for next to nothing (100 credits or less, `StealPrice` in settings.json) right away.
- Jumps so you aren't kicked for idling, rejoins after disconnects, waits out server resets.
- Tracks fights. **F6** bets on a random fighter, **F7** on the best guess. It never bets without a key press.
- **F8** stops everything. It has no code to sell or trade.

## Spending limits (`settings.json`)

| Setting | Meaning |
|---|---|
| `DropSpendRare` | Most to spend on a rare drop |
| `DropSpend` | Most to spend on any other drop (less when many copies were made) |
| `DropLowStock` | This many copies or fewer counts as rare |
| `DropBigPrice` | Above this price it buys 2 if rare, otherwise 1 |
| `SavePercentForDrops` | Resale buys and investments always leave this share of the money you started the day with (70 = 70%) |
| `SaveForRareDrops` | The same as a fixed amount of credits, if you prefer that (0 = off) |
| `PracticeMode` | `true` = only says what it would buy |

## Updating

Press F8, download the newest zip, and extract it over the old folder (replace the files). What the PC has learned about prices stays there. If you changed `settings.json`, keep a copy and put it back.

Downloads come with the last week of fights, so F7 has something to go on. Only the last 7 days count (`FightDays`), because usernames get traded and a name may belong to someone else now.
