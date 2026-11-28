# Weapon Lock

A mod for [Dungeon Rampage Haxe](https://github.com/Tutez64/Dungeon-Rampage-Haxe) that locks your weapons and pets so that they cannot be sold by mistake.

<!-- drh:show -->
In the inventory, select a weapon or a pet: a padlock shows beside the **Sell** button of its card. Click it to lock it, and again to unlock it.

- A locked weapon's or pet's **Sell** button is covered by a **LOCKED** plate and disabled: it cannot be sold until it is unlocked.
- Locked weapons and pets carry a gold padlock on the bottom right corner of their slot's frame.
- **Lock weapon or pet** (F9 by default, at the end of CONTROLS) locks or unlocks the one under the mouse, or the one on the card.
- **Padlocks**, in the settings menu (the MODS tab from DRH 18, ADVANCED on DRH 17), shows or hides the padlocks on the slots.

Locks are kept between sessions, for each account apart. They only stop the inventory's Sell button: equipping, upgrading and everything else work as usual.
<!-- /drh:show -->

## How it works

- `src/ui/Art.hx`: the padlock, drawn like the game's own marks (black outline, flat shading, a slight tilt).
- `src/Main.hx`: finds the open inventory (`town.InventoryTownSubState`) and its item card (`uI.inventory.ItemInfoCard`). It wraps the card's sell callback, which the Sell button calls before the game asks to confirm the sale, so that a locked weapon or pet goes no further, and disables the button while the card shows one. It draws the padlocks on the overlay.

It reads the game's own classes, so it is an `extends` mod and a DRH update may break it. The locked weapons and pets are kept in `locked.json` in the mod's data folder, by account and weapon or pet id; its options and key are the `api`'s, in `settings.json`.

## License

See [LICENSE](LICENSE).
