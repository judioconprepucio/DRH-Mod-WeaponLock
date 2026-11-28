package mods.weapon_lock;

import account.InventoryBaseInfo;
import account.ItemInfo;
import account.PetInfo;
import brain.stateMachine.State;
import brain.stateMachine.StateMachine;
import brain.uI.UIButton;
import brain.uI.UIObject;
import haxe.Json;
import mods.api.Context;
import mods.api.Mod;
import mods.api.settings.Flag;
import mods.api.settings.KeyAction;
import mods.weapon_lock.ui.Art;
import openfl.Vector;
import openfl.display.DisplayObject;
import openfl.display.DisplayObjectContainer;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.events.MouseEvent;
import openfl.geom.Rectangle;
import openfl.text.TextField;
import openfl.text.TextFormat;
import sys.FileSystem;
import sys.io.File;
import town.InventoryTownSubState;
import uI.inventory.UIInventoryItem;

/**
 * Locks weapons and pets so that they cannot be sold by mistake. A padlock beside the Sell button of
 * the inventory's card locks or unlocks the weapon or pet it shows, as does a key over one. A locked
 * one's Sell button is covered and disabled, and the card's sell callback refuses it, whatever reaches it.
 */
class Main extends Mod {
	/** F9 by default: the game binds most letters, and F6 / F7 are Weapon Rater's. */
	static inline final KEY_LOCK = 120;

	/** Frames between two looks at the inventory. */
	static inline final EVERY = 4;

	var ctx:Context;

	/** The open inventory, from its state's enter to its exit. */
	var inventoryState:State;

	/** The padlocks on the locked weapons' slots, one sprite each, reused; they take no clicks. */
	var marks:Sprite;

	var badges:Array<Sprite> = [];

	/** The padlock button beside the card's Sell button, and its two looks. */
	var cardButton:Sprite;

	var cardShut:Sprite;

	var cardOpen:Sprite;

	/** Over the Sell button of a locked weapon: a plate saying LOCKED, which also takes the clicks. */
	var sellCover:Sprite;

	var sellCoverText:TextField;

	var padlocksOption:Flag;

	var lockKey:KeyAction;

	var frame:Int = 0;

	/** The locked weapons of the account playing, by their database id; null until the account is read. */
	var locked:Map<String, Bool>;

	var accountId:String;

	/** The whole file: each account's locked weapons. */
	var saved:Dynamic;

	/** The card whose sell callback is guarded, and the weapon whose Sell button this mod disabled. */
	var guardedCard:Dynamic;

	var disabledInfo:Dynamic;

	var failed:Bool = false;

	override public function init(context:Context):Void {
		ctx = context;
		marks = new Sprite();
		marks.mouseEnabled = marks.mouseChildren = false;
		ctx.overlay.addChild(marks);

		sellCover = new Sprite();
		sellCover.visible = false;
		ctx.overlay.addChild(sellCover);

		cardButton = new Sprite();
		cardButton.buttonMode = true;
		cardButton.useHandCursor = true;
		cardButton.visible = false;
		// A round hit area a little larger than the padlock, drawn see-through
		cardButton.graphics.beginFill(0x000000, 0.001);
		cardButton.graphics.drawCircle(0, 0, 20);
		cardButton.graphics.endFill();
		cardShut = Art.padlock(1.45, true);
		cardOpen = Art.padlock(1.45, false);
		cardButton.addChild(cardShut);
		cardButton.addChild(cardOpen);
		cardButton.addEventListener(MouseEvent.CLICK, function(e:MouseEvent) {
			toggle(cardInfo());
		});
		// Grows a little under the mouse, as the game's buttons do
		cardButton.addEventListener(MouseEvent.ROLL_OVER, function(e:MouseEvent) {
			cardButton.scaleX = cardButton.scaleY = 1.12;
		});
		cardButton.addEventListener(MouseEvent.ROLL_OUT, function(e:MouseEvent) {
			cardButton.scaleX = cardButton.scaleY = 1;
		});
		ctx.overlay.addChild(cardButton);

		padlocksOption = ctx.settings.flag("padlocks", "Padlocks", "Show a padlock on each locked weapon and pet of the inventory.", true);
		lockKey = ctx.keys.action("toggle_lock", "Lock weapon or pet", "Locks or unlocks the weapon or pet under the mouse, or the one on the inventory's card.",
			KEY_LOCK);
		lockKey.onPress(function() {
			var info = hoveredInfo();
			if (info == null)
				info = cardInfo();
			toggle(info);
		});

		ctx.core.onStateEnter(function(machine:StateMachine, state:State) {
			if (Std.isOfType(state, InventoryTownSubState))
				inventoryState = state;
		});
		ctx.core.onStateExit(function(machine:StateMachine, state:State) {
			if (state == inventoryState)
				inventoryState = null;
		});
		ctx.overlay.addEventListener(Event.ENTER_FRAME, onFrame);
		ctx.log("loaded");
	}

	function onFrame(_:Event):Void {
		if (++frame % EVERY != 0)
			return;
		refresh();
	}

	function refresh():Void {
		var used = 0;
		var ui = inventory();
		try {
			if (ui != null && readAccount()) {
				guardCard(ui);
				// A popup (the sale's confirmation, among others) dims the screen and sits over the
				// inventory: the overlay would draw over it
				if (!popupShown()) {
					if (padlocksOption.value)
						used = placeBadges(ui);
					placeCardButton(ui);
				} else
					hideCard();
			} else
				hideCard();
		} catch (e:Dynamic) {
			hideCard();
			if (!failed) {
				failed = true;
				ctx.log("cannot look at the inventory: " + e);
			}
		}
		for (i in used...badges.length)
			badges[i].visible = false;
	}

	function hideCard():Void {
		cardButton.visible = false;
		sellCover.visible = false;
	}

	function popupShown():Bool {
		var facade = ctx.core.facade;
		return facade != null && facade.sceneGraphManager != null && facade.sceneGraphManager.popupCurtainShown;
	}

	/** The inventory's UI while it is open, else null. */
	function inventory():Dynamic {
		return inventoryState == null ? null : Reflect.field(inventoryState, "mUIInventory");
	}

	/** The card's weapon when the card shows one, else null. */
	function cardInfo():Dynamic {
		var ui = inventory();
		var card:Dynamic = ui == null ? null : Reflect.field(ui, "mInfoCard");
		if (card == null)
			return null;
		var root = uiRoot(card);
		if (root == null || !shown(root))
			return null;
		var info:Dynamic = Reflect.field(card, "mInfo");
		return isWeapon(info) ? info : null;
	}

	/** The weapon whose inventory slot is under the mouse, else null. */
	function hoveredInfo():Dynamic {
		var ui = inventory();
		if (ui == null)
			return null;
		var items:Vector<UIInventoryItem> = Reflect.field(ui, "mItems");
		if (items == null)
			return null;
		for (i in 0...items.length) {
			var entry = items[i];
			if (entry == null)
				continue;
			var info:Dynamic = Reflect.field(entry, "mInfo");
			var item = uiRoot(entry);
			var slot:DisplayObjectContainer = Reflect.field(entry, "mParentSlot");
			if (!isWeapon(info) || item == null || slot == null || !shown(item))
				continue;
			var b = frameBounds(slot, item);
			if (b != null && b.contains(marks.mouseX, marks.mouseY))
				return info;
		}
		return null;
	}

	/**
	 * Wraps the card's sell callback once per card: the Sell button calls it with the card's item, and
	 * it asks the game to confirm the sale. For a locked weapon it does nothing. Also keeps the Sell
	 * button disabled while the card shows a locked weapon.
	 */
	function guardCard(ui:Dynamic):Void {
		var card:Dynamic = Reflect.field(ui, "mInfoCard");
		if (card == null)
			return;
		if (card != guardedCard) {
			var original:Dynamic = Reflect.field(card, "mSellItemCallback");
			if (original == null)
				return;
			Reflect.setField(card, "mSellItemCallback", function(info:Dynamic) {
				if (isLocked(info)) {
					ctx.log("kept a locked " + idOf(info) + " from being sold");
					return;
				}
				Reflect.callMethod(null, original, [info]);
			});
			guardedCard = card;
			disabledInfo = null;
			ctx.log("guarding the inventory card's Sell button");
		}
		var button:UIButton = Reflect.field(card, "mSellButton");
		var info:Dynamic = Reflect.field(card, "mInfo");
		if (button == null)
			return;
		if (disabledInfo != null && disabledInfo != info)
			// The card shows another item: the game set its button itself
			disabledInfo = null;
		if (isLocked(info)) {
			if (button.enabled)
				button.enabled = false;
			disabledInfo = info;
		} else if (disabledInfo != null) {
			// Unlocked while shown: give the button back
			button.enabled = true;
			disabledInfo = null;
		}
	}

	/** A padlock on each locked weapon's slot that shows; returns how many badges it used. */
	function placeBadges(ui:Dynamic):Int {
		var items:Vector<UIInventoryItem> = Reflect.field(ui, "mItems");
		if (items == null)
			return 0;
		var covers = tooltipBounds(items);
		var used = 0;
		for (i in 0...items.length) {
			var entry = items[i];
			if (entry == null)
				continue;
			var info:Dynamic = Reflect.field(entry, "mInfo");
			if (!isLocked(info))
				continue;
			// An empty slot hides its item but keeps its last info: only a shown item counts
			var item = uiRoot(entry);
			var slot:DisplayObjectContainer = Reflect.field(entry, "mParentSlot");
			if (item == null || slot == null || !shown(item))
				continue;
			var b = frameBounds(slot, item);
			if (b == null)
				continue;
			// On the frame's bottom right corner, as the game's own X sits on the top right one: clear of the
			// modifier icons other mods draw along the bottom (the third ends some 18 px from the edge), and of
			// Weapon Rater's coin or crown (top left) and arrow (top right)
			var x = b.x + b.width - 7, y = b.y + b.height - 11;
			var hidden = false;
			for (c in covers)
				if (c.intersects(new Rectangle(x - 14, y - 16, 28, 30)))
					hidden = true;
			if (hidden)
				continue;
			if (used == badges.length) {
				var badge = Art.padlock(1.05, true);
				badges.push(badge);
				marks.addChild(badge);
			}
			var badge = badges[used++];
			badge.x = x;
			badge.y = y;
			badge.visible = true;
		}
		return used;
	}

	/** Where the weapon tooltips shown now are: a padlock under one would draw over it. */
	function tooltipBounds(items:Vector<UIInventoryItem>):Array<Rectangle> {
		var found:Array<Rectangle> = [];
		for (i in 0...items.length) {
			var entry = items[i];
			if (entry == null)
				continue;
			var tip:DisplayObject = Reflect.field(entry, "mWeaponTooltip");
			// The game adds a tooltip to the stage while it shows, and removes it after
			if (tip != null && tip.stage != null && visibleChain(tip))
				found.push(tip.getBounds(marks));
		}
		return found;
	}

	/**
	 * The slot's own frame, without the item in it: the item holds its selection glow and its tooltip,
	 * which would make anything placed on the slot's bounds jump about, and land rows away, on other slots.
	 * Null when the slot shows no frame: no padlock then, rather than one placed on the item.
	 */
	function frameBounds(slot:DisplayObjectContainer, item:DisplayObject):Rectangle {
		var bounds:Rectangle = null;
		for (i in 0...slot.numChildren) {
			var child = slot.getChildAt(i);
			if (child == item || !child.visible)
				continue;
			var b = child.getBounds(marks);
			if (b.width <= 0 || b.height <= 0)
				continue;
			bounds = bounds == null ? b : bounds.union(b);
		}
		return bounds;
	}

	/** The padlock button, left of the card's Sell button, while the card shows a weapon. */
	function placeCardButton(ui:Dynamic):Void {
		var info = cardInfo();
		var card:Dynamic = Reflect.field(ui, "mInfoCard");
		var button:UIButton = card == null ? null : Reflect.field(card, "mSellButton");
		var root:DisplayObject = button == null ? null : button.root;
		if (info == null || root == null || root.stage == null || !visibleChain(root)) {
			hideCard();
			return;
		}
		var b = root.getBounds(ctx.overlay);
		var shut = isLocked(info);
		cardShut.visible = shut;
		cardOpen.visible = !shut;
		// Unlocked, the padlock is only an offer: a little faded
		cardButton.alpha = shut ? 1 : 0.8;
		cardButton.x = b.x - 19;
		cardButton.y = b.y + b.height / 2 + 1;
		cardButton.visible = true;
		if (shut)
			coverSell(b, button);
		else
			sellCover.visible = false;
	}

	/**
	 * Covers the Sell button with a plate of the same size saying LOCKED, in the button's own font and
	 * outline, beside a padlock: the game's disabled button, as if the game had drawn it.
	 */
	function coverSell(b:Rectangle, button:UIButton):Void {
		if (sellCoverText == null) {
			sellCoverText = new TextField();
			sellCoverText.selectable = false;
			sellCoverText.mouseEnabled = false;
			var label:TextField = button.label;
			var format = label == null ? null : label.getTextFormat();
			if (format != null) {
				sellCoverText.embedFonts = label.embedFonts;
				sellCoverText.defaultTextFormat = new TextFormat(format.font, format.size, 0xF3E6CC, format.bold);
				sellCoverText.filters = label.filters;
			} else
				sellCoverText.defaultTextFormat = new TextFormat("_sans", 18, 0xF3E6CC, true);
			sellCoverText.text = "LOCKED";
			sellCoverText.width = sellCoverText.textWidth + 8;
			sellCoverText.height = sellCoverText.textHeight + 6;
			sellCover.addChild(sellCoverText);
			var icon = Art.padlock(0.95, true);
			icon.name = "icon";
			sellCover.addChild(icon);
		}
		var g = sellCover.graphics;
		g.clear();
		var w = b.width, h = b.height, corner = Math.min(h * 0.45, 16);
		// The plate: dark outline, a muted brown like the game's greyed buttons, a light top band
		g.lineStyle(3, Art.OUTLINE, 1);
		g.beginFill(0x6E5C49);
		g.drawRoundRect(1.5, 1.5, w - 3, h - 3, corner, corner);
		g.endFill();
		g.lineStyle();
		g.beginFill(0x8A765F);
		g.drawRoundRect(4, 4, w - 8, (h - 8) * 0.45, corner * 0.7, corner * 0.7);
		g.endFill();
		g.beginFill(0x4E4034);
		g.drawRoundRect(4, 4 + (h - 8) * 0.78, w - 8, (h - 8) * 0.22, corner * 0.5, corner * 0.5);
		g.endFill();
		var icon = sellCover.getChildByName("icon");
		var total = 26 + sellCoverText.width;
		icon.x = (w - total) / 2 + 11;
		icon.y = h / 2 + 1;
		sellCoverText.x = icon.x + 15;
		sellCoverText.y = (h - sellCoverText.height) / 2 + 1;
		sellCover.x = b.x;
		sellCover.y = b.y;
		sellCover.visible = true;
	}

	function toggle(info:Dynamic):Void {
		if (!isWeapon(info) || !readAccount())
			return;
		var id = idOf(info);
		if (locked.exists(id)) {
			locked.remove(id);
			ctx.log("unlocked " + id);
		} else {
			locked.set(id, true);
			ctx.log("locked " + id);
		}
		save();
		refresh();
	}

	/** A weapon or a pet: what can be locked. Not the power-ups, chests and other stacks. */
	function isWeapon(info:Dynamic):Bool {
		if (info == null)
			return false;
		if (Std.isOfType(info, PetInfo))
			return true;
		if (!Std.isOfType(info, ItemInfo))
			return false;
		var item:ItemInfo = info;
		return item.gmWeaponItem != null;
	}

	function isLocked(info:Dynamic):Bool {
		return locked != null && isWeapon(info) && locked.exists(idOf(info));
	}

	/** A weapon by its database id alone, a pet as `pet:` and its id: the two are counted apart. */
	static function idOf(info:Dynamic):String {
		var base:InventoryBaseInfo = info;
		var id = Std.string(base.databaseId);
		return Std.isOfType(info, PetInfo) ? "pet:" + id : id;
	}

	function path():String {
		return ctx.data + "/locked.json";
	}

	/**
	 * Reads the locked weapons of the account playing, once it is known, and again if another account
	 * plays. False while there is no account yet.
	 */
	function readAccount():Bool {
		// dbAccountInfo and id are properties with getters: Reflect.field would not call them
		var facade = ctx.core.facade;
		if (facade == null || facade.dbAccountInfo == null)
			return false;
		var id = Std.string(facade.dbAccountInfo.id);
		if (locked != null && id == accountId)
			return true;
		accountId = id;
		locked = new Map();
		saved = null;
		try {
			if (FileSystem.exists(path()))
				saved = Json.parse(File.getContent(path()));
		} catch (e:Dynamic) {
			ctx.log("cannot read the locked weapons: " + e);
		}
		if (saved == null || saved.accounts == null)
			saved = {accounts: {}};
		var ids:Array<Dynamic> = Reflect.field(saved.accounts, accountId);
		if (ids != null)
			for (weapon in ids)
				locked.set(Std.string(weapon), true);
		ctx.log(Lambda.count(locked) + " locked");
		return true;
	}

	function save():Void {
		var ids:Array<String> = [];
		for (id in locked.keys())
			ids.push(id);
		Reflect.setField(saved.accounts, accountId, ids);
		try {
			File.saveContent(path(), Json.stringify(saved));
		} catch (e:Dynamic) {
			ctx.log("cannot save the locked weapons: " + e);
		}
	}

	/** The display object of a game UI object; `root` is a property with a getter. */
	static function uiRoot(object:Dynamic):DisplayObject {
		var typed:UIObject = object;
		return typed.root;
	}

	/** On the stage, and neither it nor a parent hidden. */
	static function shown(object:DisplayObject):Bool {
		return object.stage != null && visibleChain(object);
	}

	static function visibleChain(object:DisplayObject):Bool {
		var node = object;
		while (node != null) {
			if (!node.visible || node.alpha <= 0)
				return false;
			node = node.parent;
		}
		return true;
	}

	override public function dispose():Void {
		ctx.overlay.removeEventListener(Event.ENTER_FRAME, onFrame);
		var card = guardedCard;
		guardedCard = null;
		if (card != null && disabledInfo != null) {
			var button:UIButton = Reflect.field(card, "mSellButton");
			if (button != null)
				button.enabled = true;
		}
	}
}
