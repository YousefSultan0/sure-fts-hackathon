// Shared timing for every zakat animation, so they all feel like one system.
export const DURATION = {
  short: 200, // disclosure open/close
  medium: 650, // count-up, bar fills
  entrance: 360,
};
export const EASE_OUT = "cubic-bezier(0.22, 1, 0.36, 1)";

export function prefersReducedMotion() {
  return window.matchMedia?.("(prefers-reduced-motion: reduce)").matches;
}

// Entrance animations run once per page visit. Turbo replaces <body> on a
// visit but keeps it when only a frame refreshes, so a flag on <body> means
// "already played" for frame updates (e.g. after changing a purpose).
export function firstRenderOfVisit() {
  return document.body.dataset.zakatEntered !== "true";
}

export function markVisitRendered() {
  document.body.dataset.zakatEntered = "true";
}

// Values last shown per key, so a refreshed figure counts from its previous
// value instead of from zero.
export const lastValues = new Map();

// Springs for Motion (motion.dev). One feel for every zakat dialog: quick,
// settled, no bounce.
export const SPRING = { type: "spring", stiffness: 420, damping: 36, mass: 1 };
export const SPRING_SOFT = {
  type: "spring",
  stiffness: 260,
  damping: 30,
  mass: 1,
};

// Motion is loaded on first use, so pages without a zakat dialog never
// download it. Resolves to null if it can't load; callers then skip the
// animation and just show the end state.
let motionModule;
export function loadMotion() {
  motionModule ??= import("motion").catch(() => null);
  return motionModule;
}

// A dialog panel scaling up into place, then its marked items rising in.
export async function dialogEntrance(panel, items = []) {
  if (!panel) return;
  const motion = prefersReducedMotion() ? null : await loadMotion();
  if (!motion) {
    panel.style.opacity = "";
    return;
  }
  const { animate, stagger } = motion;
  animate(panel, { opacity: [0, 1], y: [16, 0], scale: [0.97, 1] }, SPRING);
  if (items.length > 0) {
    animate(
      items,
      { opacity: [0, 1], y: [8, 0] },
      { ...SPRING_SOFT, delay: stagger(0.04, { startDelay: 0.08 }) },
    );
  }
}

// The pay wizard's panel height, kept when its form is sent so the success
// step that replaces it opens at the same size instead of shrinking.
export const payDialogSize = { height: null };
