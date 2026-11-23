package mods.weapon_lock.ui;

import openfl.display.Graphics;
import openfl.display.Sprite;

/**
 * The padlock, drawn the way the game draws its own marks and icons: a thick black outline, flat
 * cel shading (a light band on top, a dark one below, a white glint) rather than smooth gradients, and
 * a slight tilt, so that it reads as hand drawn next to the game's art.
 */
class Art {
	public static inline final OUTLINE = 0x1A120B;

	/** A padlock in a sprite of its own, centred on its origin and tilted. `scale` 1 is about 22 px tall. */
	public static function padlock(scale:Float, shut:Bool):Sprite {
		var sprite = new Sprite();
		sprite.mouseEnabled = sprite.mouseChildren = false;
		draw(sprite.graphics, scale, shut);
		sprite.rotation = shut ? -12 : -6;
		return sprite;
	}

	/** Draws the padlock centred on (0, 0): gold and shut, or steel grey with its shackle open. */
	public static function draw(g:Graphics, s:Float, shut:Bool):Void {
		var base = shut ? 0xF5B52E : 0xA8A196;
		var light = shut ? 0xFFE27A : 0xD6D0C6;
		var dark = shut ? 0xC27A14 : 0x77716A;
		var steel = shut ? 0xD8D2C8 : 0xC4BEB4;

		var w = 16 * s, h = 12.5 * s, corner = 5 * s;
		var left = -w / 2, top = -h / 2 + 3.5 * s;
		var r = 5 * s;
		// Open: the shackle rises, and its right leg comes out of the body
		var lift = shut ? 0.0 : 4.5 * s;
		var archY = top - lift;

		// Shackle: black, then steel, then a glint on its left leg
		g.lineStyle(6.5 * s, OUTLINE, 1);
		shackle(g, archY, r, top + 2 * s, shut ? top + 2 * s : archY - 1.5 * s);
		g.lineStyle(3.6 * s, steel, 1);
		shackle(g, archY, r, top + 2 * s, shut ? top + 2 * s : archY - 1.5 * s);
		g.lineStyle(1.1 * s, 0xFFFFFF, 0.75);
		g.moveTo(-r - 0.6 * s, top);
		g.lineTo(-r - 0.6 * s, archY - r * 0.5);

		// Body: outlined, then the light top band and the dark bottom band inside it
		g.lineStyle(2.6 * s, OUTLINE, 1);
		g.beginFill(base);
		g.drawRoundRect(left, top, w, h, corner, corner);
		g.endFill();
		g.lineStyle();
		g.beginFill(light);
		g.drawRoundRect(left + 1.6 * s, top + 1.4 * s, w - 3.2 * s, h * 0.36, corner * 0.6, corner * 0.6);
		g.endFill();
		g.beginFill(dark);
		g.drawRoundRect(left + 1.6 * s, top + h * 0.72, w - 3.2 * s, h * 0.2, corner * 0.5, corner * 0.5);
		g.endFill();
		// Glint, top left
		g.beginFill(0xFFFFFF, 0.85);
		g.drawRoundRect(left + 2.6 * s, top + 2.2 * s, 3.2 * s, 1.8 * s, 1.8 * s, 1.8 * s);
		g.endFill();

		// Keyhole
		g.beginFill(OUTLINE);
		g.drawCircle(0, top + h * 0.47, 1.9 * s);
		g.moveTo(-1.1 * s, top + h * 0.5);
		g.lineTo(1.1 * s, top + h * 0.5);
		g.lineTo(1.5 * s, top + h * 0.8);
		g.lineTo(-1.5 * s, top + h * 0.8);
		g.lineTo(-1.1 * s, top + h * 0.5);
		g.endFill();
	}

	/** The shackle's arch, over the body's centre, its left leg down to `leftFoot` and its right to `rightFoot`. */
	static function shackle(g:Graphics, archY:Float, r:Float, leftFoot:Float, rightFoot:Float):Void {
		g.moveTo(-r, leftFoot);
		g.lineTo(-r, archY - r * 0.3);
		g.curveTo(-r, archY - r * 1.7, 0, archY - r * 1.7);
		g.curveTo(r, archY - r * 1.7, r, archY - r * 0.3);
		g.lineTo(r, Math.max(rightFoot, archY - r * 0.3));
	}
}
