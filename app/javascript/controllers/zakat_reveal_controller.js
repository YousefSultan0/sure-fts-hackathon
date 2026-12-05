import { Controller } from "@hotwired/stimulus";
import {
  DURATION,
  EASE_OUT,
  firstRenderOfVisit,
  markVisitRendered,
  prefersReducedMotion,
} from "utils/zakat_motion";

// Entrance and fill animations for the zakat page. Everything animates with
// transform, opacity or a size inside a fixed box, so the layout never shifts.
//
// - `card` targets fade up once per visit, staggered (not on frame refreshes).
// - `bar` targets grow to their inline width (progress and composition bars).
// - `ring` targets draw their progress arc (DS::ProgressRing).
export default class extends Controller {
  static targets = ["card", "bar", "ring"];

  connect() {
    if (prefersReducedMotion()) return;

    if (firstRenderOfVisit()) {
      this.cardTargets.forEach((card, index) => {
        card.animate(
          [
            { opacity: 0, transform: "translateY(6px)" },
            { opacity: 1, transform: "none" },
          ],
          {
            duration: DURATION.entrance,
            delay: Math.min(index * 45, 270),
            easing: EASE_OUT,
            fill: "backwards",
          },
        );
      });
      markVisitRendered();
    }

    this.barTargets.forEach((bar) => this.growBar(bar));
    this.ringTargets.forEach((ring) => this.drawRing(ring));
  }

  growBar(bar) {
    bar.animate([{ transform: "scaleX(0)" }, { transform: "scaleX(1)" }], {
      duration: DURATION.medium,
      easing: EASE_OUT,
    });
    bar.style.transformOrigin = "left center";
  }

  drawRing(ring) {
    ring.querySelectorAll("circle[stroke-dasharray]").forEach((arc) => {
      const total = Number.parseFloat(arc.getAttribute("stroke-dasharray"));
      const offset = arc.getAttribute("stroke-dashoffset") || "0";
      if (!Number.isFinite(total)) return;
      arc.animate(
        [{ strokeDashoffset: `${total}` }, { strokeDashoffset: offset }],
        {
          duration: DURATION.medium,
          easing: EASE_OUT,
        },
      );
    });
  }
}
