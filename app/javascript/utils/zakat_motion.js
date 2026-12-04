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
