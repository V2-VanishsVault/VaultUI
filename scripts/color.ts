/**
 * Color conversions for the build scripts: OKLCH and OKLab to sRGB, and back.
 *
 * These are the same steps, matrices and clipping as VaultComponentsLib's Core/Color.lua (CSS Color
 * 4's matrices, the ones V2's own converter, colorjs.io, uses), so a color the build converts here
 * comes out exactly as the library would convert it at load. color.test.ts checks this file against
 * V2's own HEX stylesheet for all 572 palette colors.
 *
 * sRGB values are gamma-encoded, 0..1. OKLCH is L 0..1, C 0 and up, H in degrees.
 */

export type Rgb = [number, number, number];
export type Lab = [number, number, number];

const clamp01 = (x: number): number => Math.max(0, Math.min(1, x));

/** The sRGB transfer function, linear light to gamma-encoded. */
export function toGamma(x: number): number {
  return x <= 0.0031308 ? 12.92 * x : 1.055 * x ** (1 / 2.4) - 0.055;
}

/** Gamma-encoded sRGB to linear light. */
export function toLinear(x: number): number {
  return x <= 0.04045 ? x / 12.92 : ((x + 0.055) / 1.055) ** 2.4;
}

/** A cube root that keeps the sign (as Core/Color.lua's cbrt). */
function cbrt(x: number): number {
  return x < 0 ? -((-x) ** (1 / 3)) : x ** (1 / 3);
}

/** OKLab to linear sRGB: OKLab -> LMS (cubed) -> XYZ (D65) -> linear sRGB. Unclipped. */
export function oklabToLinear(L: number, a: number, b: number): Rgb {
  const l = (L + 0.3963377773761749 * a + 0.2158037573099136 * b) ** 3;
  const m = (L - 0.1055613458156586 * a - 0.0638541728258133 * b) ** 3;
  const s = (L - 0.0894841775298119 * a - 1.2914855480194092 * b) ** 3;
  const x = 1.2268798758459243 * l - 0.5578149944602171 * m + 0.2813910456659647 * s;
  const y = -0.0405757452148008 * l + 1.112286803280317 * m - 0.0717110580655164 * s;
  const z = -0.0763729366746601 * l - 0.4214933324022432 * m + 1.5869240198367816 * s;
  return [
    3.2409699419045226 * x - 1.537383177570094 * y - 0.4986107602930034 * z,
    -0.9692436362808796 * x + 1.8759675015077202 * y + 0.04155505740717559 * z,
    0.05563007969699366 * x - 0.20397695888897652 * y + 1.0569715142428786 * z,
  ];
}

/** Linear sRGB to OKLab. */
export function linearToOklab(r: number, g: number, b: number): Lab {
  const x = 0.41239079926595934 * r + 0.357584339383878 * g + 0.1804807884018343 * b;
  const y = 0.21263900587151027 * r + 0.715168678767756 * g + 0.07219231536073371 * b;
  const z = 0.01933081871559182 * r + 0.11919477979462598 * g + 0.9505321522496607 * b;
  const l = cbrt(0.819022437996703 * x + 0.3619062600528904 * y - 0.1288737815209879 * z);
  const m = cbrt(0.0329836539323885 * x + 0.9292868615863434 * y + 0.0361446663506424 * z);
  const s = cbrt(0.0481771893596242 * x + 0.2642395317527308 * y + 0.6335478284694309 * z);
  return [
    0.210454268309314 * l + 0.7936177747023054 * m - 0.0040720430116193 * s,
    1.9779985324311684 * l - 2.42859224204858 * m + 0.450593709617411 * s,
    0.0259040424655478 * l + 0.7827717124575296 * m - 0.8086757549230774 * s,
  ];
}

/** OKLCH to OKLab. */
export function oklchToOklab(L: number, C: number, H: number): Lab {
  const h = (H * Math.PI) / 180;
  return [L, C * Math.cos(h), C * Math.sin(h)];
}

/** OKLab to gamma-encoded sRGB, each channel clipped to 0..1 on its own (V2's way). */
export function oklabToSrgb(L: number, a: number, b: number): Rgb {
  const [r, g, bl] = oklabToLinear(L, a, b);
  return [toGamma(clamp01(r)), toGamma(clamp01(g)), toGamma(clamp01(bl))];
}

/** OKLCH to gamma-encoded sRGB, clipped per channel: Core/Color.lua's Color.FromOKLCH. */
export function oklchToSrgb(L: number, C: number, H: number): Rgb {
  return oklabToSrgb(...oklchToOklab(L, C, H));
}

/** Gamma-encoded sRGB to OKLab. */
export function srgbToOklab(r: number, g: number, b: number): Lab {
  return linearToOklab(toLinear(clamp01(r)), toLinear(clamp01(g)), toLinear(clamp01(b)));
}

/** A 0..1 channel as a byte, rounded half up. */
export function toByte(x: number): number {
  return Math.round(clamp01(x) * 255);
}

/** sRGB (0..1) to "#rrggbb". */
export function toHex([r, g, b]: Rgb): string {
  return `#${[r, g, b].map((c) => toByte(c).toString(16).padStart(2, "0")).join("")}`;
}
