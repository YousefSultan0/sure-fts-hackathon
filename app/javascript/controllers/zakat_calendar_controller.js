import { Controller } from "@hotwired/stimulus";
import { DURATION, EASE_OUT, prefersReducedMotion } from "utils/zakat_motion";

// The zakat year card's day roller. Days from a month before the zakat year
// to a month after its due date sit on a horizontal track; the day in the
// middle is the selected one, and the heading above shows it in the chosen
// calendar (Hijri or Gregorian) with the same day in the other one. Days bend
// down and fade away from the middle, like a dial.
//
// Moves by touch (native scroll), mouse drag, the mouse wheel, the arrow keys,
// clicking a day, or the jump buttons. Days are plain integers (days since
// 1970-01-01 UTC) so no time zone can shift a date.
const VISIBLE_DAYS = 7;
const MARGIN_DAYS = 30;
const DAY_MS = 86_400_000;
const UNIX_EPOCH_JDN = 2_440_588;
const HIJRI_EPOCH_JDN = 1_948_440;
const WHEEL_STEP = 40;
const DRAG_THRESHOLD = 4;

// The tabular Islamic calendar: the same arithmetic as Zakat::Hijri.
function hijriToJdn(year, month, day) {
  return (
    day +
    Math.ceil(29.5 * (month - 1)) +
    (year - 1) * 354 +
    Math.floor((3 + 11 * year) / 30) +
    HIJRI_EPOCH_JDN -
    1
  );
}

function toHijri(dayNumber) {
  const jdn = dayNumber + UNIX_EPOCH_JDN;
  const year = Math.floor((30 * (jdn - HIJRI_EPOCH_JDN) + 10_646) / 10_631);
  const month = Math.min(
    Math.ceil((jdn - (29 + hijriToJdn(year, 1, 1))) / 29.5) + 1,
    12,
  );
  return { year, month, day: jdn - hijriToJdn(year, month, 1) + 1 };
}

function parseDay(iso) {
  if (!iso) return null;
  const [year, month, day] = iso.split("-").map(Number);
  return Math.floor(Date.UTC(year, month - 1, day) / DAY_MS);
}

function toDate(dayNumber) {
  return new Date(dayNumber * DAY_MS);
}

function interpolate(template, values) {
  return template.replace(/%\{(\w+)\}/g, (_, key) => values[key] ?? "");
}

function classList(value) {
  return (value || "").split(/\s+/).filter(Boolean);
}

export default class extends Controller {
  static targets = [
    "track",
    "dayTemplate",
    "styles",
    "segment",
    "heading",
    "month",
    "year",
    "day",
    "status",
  ];

  static values = {
    calendar: String,
    today: String,
    start: String,
    due: String,
    hawlDays: Number,
    locale: String,
    hijriMonths: Array,
    gregorianMonths: Array,
    weekdays: Array,
    labels: Object,
  };

  connect() {
    this.todayDay = parseDay(this.todayValue);
    this.startDay = parseDay(this.startValue);
    this.dueDay = parseDay(this.dueValue);
    this.firstDay =
      Math.min(this.startDay ?? this.todayDay, this.todayDay) - MARGIN_DAYS;
    const lastDay =
      Math.max(this.dueDay ?? this.todayDay, this.todayDay) + MARGIN_DAYS;
    this.count = lastDay - this.firstDay + 1;
    this.selected = null;
    this.pending = null;
    this.wheelDelta = 0;
    this.cellWidth = 0;
    this.styles = this.stylesTarget.dataset;
    this.gregorianFormat = new Intl.DateTimeFormat(
      this.localeValue || undefined,
      {
        day: "numeric",
        month: "long",
        year: "numeric",
        timeZone: "UTC",
      },
    );

    this.#build();
    this.#select(this.todayDay - this.firstDay, { animate: false });

    this.resizeObserver = new ResizeObserver(() => this.#layout());
    this.resizeObserver.observe(this.trackTarget);
    this.#layout();
  }

  disconnect() {
    this.resizeObserver?.disconnect();
    if (this.frame) cancelAnimationFrame(this.frame);
    this.#endDrag();
  }

  // ---- input -----------------------------------------------------------

  scrolled() {
    if (this.frame) return;
    this.frame = requestAnimationFrame(() => {
      this.frame = null;
      this.#update();
    });
  }

  key(event) {
    const steps = {
      ArrowRight: 1,
      ArrowLeft: -1,
      PageDown: 7,
      PageUp: -7,
    };
    if (event.key in steps) {
      event.preventDefault();
      this.#move(steps[event.key]);
    } else if (event.key === "Home") {
      event.preventDefault();
      this.#goTo(this.todayDay - this.firstDay);
    }
  }

  // A vertical wheel moves one day per notch; horizontal scrolling (a
  // trackpad swipe) is left to the browser.
  wheel(event) {
    if (Math.abs(event.deltaX) > Math.abs(event.deltaY)) return;
    event.preventDefault();
    this.wheelDelta += event.deltaY;
    if (Math.abs(this.wheelDelta) >= WHEEL_STEP) {
      this.#move(Math.sign(this.wheelDelta));
      this.wheelDelta = 0;
    }
  }

  // Mouse drag; touch scrolls natively.
  grab(event) {
    if (event.pointerType !== "mouse" || event.button !== 0) return;
    this.drag = {
      x: event.clientX,
      left: this.trackTarget.scrollLeft,
      moved: false,
    };
    this.onDragMove = (e) => this.#dragMove(e);
    this.onDragEnd = () => this.#endDrag(true);
    window.addEventListener("pointermove", this.onDragMove);
    window.addEventListener("pointerup", this.onDragEnd, { once: true });
  }

  pick(event) {
    if (this.suppressClick) {
      this.suppressClick = false;
      return;
    }
    this.#goTo(Number(event.currentTarget.dataset.index));
  }

  jump(event) {
    const day = {
      today: this.todayDay,
      start: this.startDay,
      due: this.dueDay,
    }[event.currentTarget.dataset.jump];
    if (day != null) this.#goTo(day - this.firstDay);
  }

  async switch(event) {
    const calendar = event.currentTarget.dataset.calendar;
    if (calendar === this.calendarValue) return;

    this.calendarValue = calendar;
    for (const segment of this.segmentTargets) {
      const active = segment.dataset.calendar === calendar;
      segment.classList.toggle("segmented-control__segment--active", active);
      segment.setAttribute("aria-pressed", String(active));
    }
    this.#savePreference(calendar);

    const parts = [this.headingTarget, this.trackTarget];
    if (prefersReducedMotion()) {
      this.#renderNumbers();
      this.#renderHeading();
      return;
    }

    const out = parts.map((el) =>
      el.animate([{ opacity: 1 }, { opacity: 0 }], {
        duration: 120,
        easing: "ease-in",
        fill: "forwards",
      }),
    );
    await Promise.all(out.map((animation) => animation.finished)).catch(
      () => {},
    );
    this.#renderNumbers();
    this.#renderHeading();
    for (const el of parts) {
      el.animate(
        [
          { opacity: 0, transform: "translateY(4px)" },
          { opacity: 1, transform: "none" },
        ],
        { duration: DURATION.short, easing: EASE_OUT },
      );
    }
    for (const animation of out) animation.cancel();
  }

  // ---- building and layout ---------------------------------------------

  #build() {
    const template = this.dayTemplateTarget.content.firstElementChild;
    const fragment = document.createDocumentFragment();
    this.leadSpacer = this.#spacer();
    fragment.append(this.leadSpacer);

    this.cells = [];
    for (let index = 0; index < this.count; index++) {
      const day = this.firstDay + index;
      const cell = template.cloneNode(true);
      cell.dataset.index = index;
      cell.setAttribute("aria-selected", "false");

      const weekday = cell.querySelector('[data-part="weekday"]');
      weekday.textContent = this.weekdaysValue[toDate(day).getUTCDay()];
      if (day === this.todayDay) {
        weekday.classList.remove("text-secondary");
        weekday.classList.add(...classList(this.styles.today));
      }

      const marker = cell.querySelector('[data-part="marker"]');
      if (day === this.startDay)
        marker.classList.add(...classList(this.styles.start));
      if (day === this.dueDay)
        marker.classList.add(...classList(this.styles.due));

      cell.number = cell.querySelector('[data-part="number"]');
      cell.tone = classList(
        this.#inYear(day) ? this.styles.inYear : this.styles.outside,
      );
      cell.number.classList.add(...cell.tone);

      this.cells.push(cell);
      fragment.append(cell);
    }

    this.trailSpacer = this.#spacer();
    fragment.append(this.trailSpacer);
    this.trackTarget.replaceChildren(fragment);
    this.#renderNumbers();
  }

  #spacer() {
    const spacer = document.createElement("div");
    spacer.setAttribute("aria-hidden", "true");
    spacer.style.flex = "none";
    return spacer;
  }

  // Seven days across, with three days of space at each end so the first
  // and last days can reach the middle.
  #layout() {
    const width = this.trackTarget.clientWidth;
    if (!width) return;

    this.cellWidth = width / VISIBLE_DAYS;
    const cellWidth = `${this.cellWidth}px`;
    for (const cell of this.cells) cell.style.width = cellWidth;
    const side = `${this.cellWidth * Math.floor(VISIBLE_DAYS / 2)}px`;
    this.leadSpacer.style.width = side;
    this.trailSpacer.style.width = side;

    this.trackTarget.scrollLeft = this.selected * this.cellWidth;
    this.#bend(this.selected);
  }

  // ---- movement ----------------------------------------------------------

  #update() {
    if (!this.cellWidth) return;
    const position = this.trackTarget.scrollLeft / this.cellWidth;
    this.#bend(position);

    const index = this.#clamp(Math.round(position));
    if (index !== this.selected) this.#select(index, { animate: true });
    if (index === this.pending) this.pending = null;
  }

  // Days sink and fade with their distance from the middle.
  #bend(position) {
    const from = Math.max(0, Math.floor(position) - VISIBLE_DAYS);
    const to = Math.min(this.count - 1, Math.ceil(position) + VISIBLE_DAYS);
    for (let index = from; index <= to; index++) {
      const distance = Math.abs(index - position);
      const cell = this.cells[index];
      cell.style.transform = `translateY(${Math.min(distance * distance * 2.4, 30)}px)`;
      cell.style.opacity = String(
        Math.max(0.12, 1 - distance * distance * 0.075),
      );
    }
  }

  #move(steps) {
    const base = this.pending ?? this.selected;
    this.#goTo(base + steps);
  }

  #goTo(index) {
    const target = this.#clamp(index);
    this.pending = target;
    this.trackTarget.scrollTo({
      left: target * this.cellWidth,
      behavior: prefersReducedMotion() ? "auto" : "smooth",
    });
  }

  #dragMove(event) {
    const dx = event.clientX - this.drag.x;
    if (!this.drag.moved && Math.abs(dx) < DRAG_THRESHOLD) return;
    if (!this.drag.moved) {
      this.drag.moved = true;
      this.trackTarget.style.scrollSnapType = "none";
      this.trackTarget.classList.add(...classList(this.styles.grabbing));
    }
    this.trackTarget.scrollLeft = this.drag.left - dx;
  }

  #endDrag(settle = false) {
    if (this.onDragMove)
      window.removeEventListener("pointermove", this.onDragMove);
    if (this.onDragEnd) window.removeEventListener("pointerup", this.onDragEnd);
    this.onDragMove = this.onDragEnd = null;
    if (!this.drag) return;

    const moved = this.drag.moved;
    this.drag = null;
    if (!moved || !settle) return;

    this.suppressClick = true;
    this.trackTarget.style.scrollSnapType = "";
    this.trackTarget.classList.remove(...classList(this.styles.grabbing));
    this.#goTo(Math.round(this.trackTarget.scrollLeft / this.cellWidth));
    // The click that ends a drag lands on whatever day is under the pointer.
    setTimeout(() => {
      this.suppressClick = false;
    }, 0);
  }

  #clamp(index) {
    return Math.min(Math.max(index, 0), this.count - 1);
  }

  // ---- rendering -------------------------------------------------------

  #select(index, { animate }) {
    const previous = this.selected;
    if (previous != null) this.#markSelected(this.cells[previous], false);
    this.selected = index;
    this.#markSelected(this.cells[index], true);
    this.#renderHeading(animate ? Math.sign(index - (previous ?? index)) : 0);
  }

  #markSelected(cell, selected) {
    const highlight = classList(this.styles.selected);
    cell.setAttribute("aria-selected", String(selected));
    if (selected) {
      cell.number.classList.remove(...cell.tone);
      cell.number.classList.add(...highlight);
    } else {
      cell.number.classList.remove(...highlight);
      cell.number.classList.add(...cell.tone);
    }
  }

  #renderNumbers() {
    const hijri = this.calendarValue === "hijri";
    this.cells.forEach((cell, index) => {
      const day = this.firstDay + index;
      cell.number.textContent = hijri
        ? toHijri(day).day
        : toDate(day).getUTCDate();
      cell.setAttribute("aria-label", this.#fullDate(day));
    });
  }

  #renderHeading(direction = 0) {
    const day = this.firstDay + this.selected;
    const hijri = toHijri(day);
    const date = toDate(day);
    const hijriLong = this.#hijriLong(hijri);
    const gregorianLong = this.gregorianFormat.format(date);

    let month;
    let dayOfMonth;
    let other;
    if (this.calendarValue === "hijri") {
      month = this.hijriMonthsValue[hijri.month - 1];
      dayOfMonth = hijri.day;
      other = `${interpolate(this.labelsValue.hijri_year, { year: hijri.year })} · ${gregorianLong}`;
    } else {
      month = this.gregorianMonthsValue[date.getUTCMonth()];
      dayOfMonth = date.getUTCDate();
      other = `${date.getUTCFullYear()} · ${hijriLong}`;
    }

    const monthChanged = this.monthTarget.textContent !== month;
    this.monthTarget.textContent = month;
    this.dayTarget.textContent = dayOfMonth;
    this.yearTarget.textContent = other;
    this.statusTarget.textContent = this.#status(day);

    if (!direction || prefersReducedMotion()) return;
    const frames = [
      { opacity: 0.3, transform: `translateY(${direction * 8}px)` },
      { opacity: 1, transform: "none" },
    ];
    const timing = { duration: 220, easing: EASE_OUT };
    this.dayTarget.getAnimations().forEach((animation) => animation.cancel());
    this.dayTarget.animate(frames, timing);
    if (monthChanged) {
      this.monthTarget
        .getAnimations()
        .forEach((animation) => animation.cancel());
      this.monthTarget.animate(frames, timing);
    }
  }

  // Where the day falls in the zakat year.
  #status(day) {
    const labels = this.labelsValue;
    let status = "";
    if (this.startDay != null) {
      if (day < this.startDay) status = labels.before;
      else if (day === this.startDay) status = labels.start;
      else if (day === this.dueDay) status = labels.due;
      else if (this.dueDay != null && day > this.dueDay) status = labels.after;
      else {
        status = interpolate(labels.day, {
          day: day - this.startDay,
          total: this.hawlDaysValue,
        });
      }
    }
    if (day !== this.todayDay) return status;
    return status ? `${labels.today} · ${status}` : labels.today;
  }

  #inYear(day) {
    return (
      this.startDay != null &&
      day >= this.startDay &&
      (this.dueDay == null || day <= this.dueDay)
    );
  }

  #hijriLong(hijri) {
    return interpolate(this.labelsValue.hijri_date, {
      day: hijri.day,
      month: this.hijriMonthsValue[hijri.month - 1],
      year: hijri.year,
    });
  }

  #fullDate(day) {
    const hijri = this.#hijriLong(toHijri(day));
    const gregorian = this.gregorianFormat.format(toDate(day));
    return this.calendarValue === "hijri"
      ? `${hijri} (${gregorian})`
      : `${gregorian} (${hijri})`;
  }

  #savePreference(calendar) {
    const token = document.querySelector('[name="csrf-token"]')?.content;
    fetch("/current_session", {
      method: "PUT",
      headers: {
        "Content-Type": "application/x-www-form-urlencoded",
        "X-CSRF-Token": token,
        Accept: "application/json",
      },
      body: new URLSearchParams({
        "current_session[tab_key]": "zakat_calendar",
        "current_session[tab_value]": calendar,
      }).toString(),
    }).catch(() => {});
  }
}
