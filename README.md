# CJS Disk Storage

Store carried items on removable disks in single-player Project Zomboid. Each Disk Drive Terminal holds up to eight disks. You can eject a disk and open its contents in another drive in the same save.

Enable ZombieBuddy, NeatUI Framework (`NeatUI_Framework`) and CJS Disk Storage (`cjsDiskStorage`). The mod ships its Java component in the `42.22/` payload.

## Use a drive

1. Open the Electrical handcraft recipes. A Disk Drive Terminal takes 6 Scrap Electronics, 2 Electrical Wire and 2 Steel Sheets. Craft at least one storage disk as well.
2. Drop the drive on the ground. Stay on the same floor within two tiles, then right-click its tile and choose **Open disk drive**. With Viewpoint enabled, you can also aim at the placed drive and activate the **Open disk panel** prompt.
3. In the left inventory pane, double-click a disk to insert it. Click an occupied slot or use **Next slot** to choose the first disk to try, then double-click an eligible carried item to deposit it. You can also select a row and choose **Deposit / insert**. For each item, deposits try the selected disk first, then the other mounted disks in slot order, wrapping from the last slot to the first. This also applies when depositing selected items from the inventory context menu.
4. To unload your inventory, select a mounted disk and click **Transfer all**. With **Inventory: All** selected, it deposits eligible items from your inventory and carried containers. Choose a bag or cart to deposit only its direct contents. In either case, **Transfer all** ignores the search, selected row and quantity. If an item is too heavy for any mounted disk’s remaining space, it stays where it is and the transfer continues with smaller items. The terminal reports how many items it deposited and how many did not fit.
5. In **Disk storage** on the right, items with the same type and display name share a row across mounted disks. Search for a slot (such as `Slot 2`) to limit the count and withdrawals to matching items. Enter the quantity you want, then double-click the row or select it and choose **Withdraw**. **Eject** returns the selected disk to your inventory.
6. To move a disk’s contents, mount both disks and click **Transfer**. Choose the source and destination slots, then click **Transfer** in the dialog. The terminal fills the chosen destination first, then tries the remaining mounted disks in the same wraparound order, skipping the source. Items that fit nowhere stay on the source disk. Search filters, row selection and the quantity field have no effect on this operation.

The title bar has eight compact slot buttons. Click a disk icon to select it. In a narrow window, hover over the icon to see the slot number and percentage used. Wider windows show the percentage beside each icon and a dash beside each empty slot. Occupied slots are green below 75%, orange from 75% to below 95%, and red at 95% or higher. A blue border marks the selected disk. The weight readout shows its used and total capacity.

The inventory dropdown defaults to **All**, which includes items inside nested containers and sends withdrawals to your main inventory. Select a bag or cart to see only its direct contents and send withdrawals into it. To see inside a nested bag, select that bag in the dropdown. Matching items with the same type and display name share a row. The count reflects the current search. Right-click a row to deposit one item or all eligible items in that stack. For disks, the same menu inserts one disk or fills the available slots. In **Disk storage**, right-click a row to withdraw one item or the whole matching stack across disks.

To move several stacks at once, click a row in either pane. **Ctrl-click** toggles individual rows and **Shift-click** selects a range in the current sort order. Right-click a selected row and choose **Deposit selected stacks** or **Withdraw selected stacks**, or use the pane’s **Deposit / insert** or **Withdraw** button. With multiple rows selected, the terminal attempts the full eligible count in each selected stack, regardless of the quantity field. Disk space and inventory capacity limit what moves. Use a disk’s individual **Insert** action to mount it.

The left pane hides worn items, attached items, favorites and all carts registered with Sauced Carts. You can still browse and deposit eligible items inside worn backpacks, favorite bags and equipped carts. Search for a container by name to see what it holds. Each pane has its own search and sort controls. Search by item name, type ID, category or source (such as `Slot 2`). Sort either pane by name, category or individual item weight, and sort disk storage by count. **Asc** and **Desc** switch the sort direction. Drag the grip in the lower-right corner of the translucent dark-gray terminal to resize it. In compact windows, the sort menu includes direction while **Transfer all** and **Transfer** remain visible as buttons. Crafting is available under **Actions**.

Each physical disk weighs 0.15 when empty or full. A carried disk has no container panel or contents preview. Vanilla and modded items share the same capacity rules. Withdrawals stop when the destination runs out of room. Before depositing an item, unequip it, detach it, clear its favorite flag and empty it if it is a bag. Animals, disks and drives are excluded from deposits. The terminal also hides keys, key rings and TransmogDE items in both panes and excludes them from deposits and disk crafting.

You can store food if the item never goes stale or rotten. This also applies to modded food. For example, the terminal accepts unopened cans of beans and dried black beans. Once you open a can of beans, its contents can spoil, so the terminal refuses the deposit. **Transfer all** leaves perishable food in its original container.

## Craft a storage disk

Each recipe makes one disk. Capacity is measured in unequipped Zomboid weight.

| Disk | Electrical level | Ingredients |
| --- | ---: | --- |
| 256 | 2 | 4 Scrap Electronics and 2 Electrical Wire |
| 1K | 4 | 4 empty 256 disks and 1 Emerald |
| 4K | 6 | 4 empty 1K disks and 1 Diamond |
| 16K | 8 | 4 empty 4K disks and 1 Amethyst |

Upgrade recipes take loose gems. To reuse a disk containing items, move its contents elsewhere in the terminal and eject it empty. If a disk was last ejected in an earlier version, insert and eject it again after emptying it. Eight 16K disks hold 131,072 weight units. Disks from retired tiers can still be opened in the drive.

## Craft with stored items

Choose **Crafting** in the terminal (under **Actions** in a compact window). The handcraft window uses the drive as a lit crafting surface. The window shows when it is indexing recipes or loading disk ingredients. Reopening the same drive reuses its ingredient list until the storage ledger changes. Each open checks current recipe eligibility. Tools and supplies in carried Sauced Carts count toward recipes. Drive crafting can spend fuel from a favorited welding torch while keeping the torch starred. Recipes that consume the whole torch still respect the favorite. Once the ingredient list refreshes, select a recipe, enter the quantity or choose **MAX**, then click **Craft** once to queue the batch. This also works with Neat Craft. Stay within two tiles on the same floor and keep the crafting window open while queued crafts run.

As each craft starts, the drive withdraws only the disk ingredients needed for that craft. Ingredients in accessible containers also count. Leave room in your inventory for the disk items the craft needs. The window previews a limited number of stored items of each type, based on the largest amount a single recipe needs. **MAX** can therefore show fewer crafts than your disks can supply. Craft another batch after the list refreshes.

## Build with stored materials

With Survival Build Mode and CJS Survival Build Mode Tweaks enabled, open **Build/Buy** anywhere in the save. The selected recipe’s **Available in storage** line shows the combined bank and disk quantity for ingredients supplied by your disks. Placement spends eligible resources from the bank first, then draws the remaining amount across mounted disks. Wire, paint and other supplies measured in uses contribute their remaining uses. Canceling before placement releases the reserved materials.

Open **Resource bank** to see how much of each resource is available across the bank and mounted disks. In single-player, choose **Withdraw X** on a resource row and enter the number of items or uses you want. The bank supplies its share first, then mounted disks supply the rest. Keep the panel open while the items move into your inventory. The **1** and **10** buttons withdraw from the bank only. In multiplayer, withdrawals use banked stock and allow up to 100 per request.

Leave the drive on the ground with its disks inserted. Its materials stay available after you leave the area or reload the save. Picking up the drive takes all its slots offline. Ejecting one disk takes only that disk offline. For drives placed before this feature was installed, visit their area once to bring them online.

## Rebuild the Java component

Run `tools/build.sh` with JDK 25. Set `PZ_GAME` to the game directory containing `projectzomboid.jar` if it differs from the script's default. The script rebuilds `42.22/media/java/DiskStorage.jar`.
