/*
 * Map My Argument: the argument as a cartoon. Two figures, you on the left and the
 * opponent on the right, trade lines in speech bubbles while the tower takes the hits.
 * The words come from the engine's combat lines; this file only draws and poses.
 *
 * Cartoon.render(label) returns markup; Cartoon.play(el, line) shows one line.
 */
(function (root) {
  "use strict";

  const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);

  // Arm angles (left arm, right arm) in degrees from hanging straight down.
  // Positive turns clockwise, so the left arm lifts outward with + and the right with −.
  const POSES = {
    idle: [14, -14],
    pointLeft: [104, -12],
    pointRight: [12, -104],
    shrug: [118, -118],
    cheer: [158, -158],
    slump: [4, -4],
  };

  const MOUTHS = {
    talk: (x, y) => `<ellipse class="mouth talk" cx="${x}" cy="${y + 7}" rx="4" ry="3"/>`,
    smile: (x, y) => `<path class="mouth" d="M${x - 6},${y + 5} Q${x},${y + 11} ${x + 6},${y + 5}"/>`,
    frown: (x, y) => `<path class="mouth" d="M${x - 6},${y + 10} Q${x},${y + 4} ${x + 6},${y + 10}"/>`,
    flat: (x, y) => `<path class="mouth" d="M${x - 5},${y + 7} L${x + 5},${y + 7}"/>`,
  };

  function figure(side, x) {
    const headY = 72, shoulder = 100;
    const dir = side === "you" ? 1 : -1;
    return `<g class="fig fig-${side}" data-side="${side}">
      <circle class="head" cx="${x}" cy="${headY}" r="17"/>
      <circle class="eye" cx="${x - 6 + dir * 2}" cy="${headY - 3}" r="2"/>
      <circle class="eye" cx="${x + 6 + dir * 2}" cy="${headY - 3}" r="2"/>
      <g class="face">${MOUTHS.flat(x + dir * 2, headY)}</g>
      <path class="sweat" d="M${x + 22 * dir},${headY - 12} q${3 * dir},6 0,9 q${-3 * dir},-3 0,-9 Z"/>
      <line class="body" x1="${x}" y1="${headY + 17}" x2="${x}" y2="142"/>
      <line class="leg" x1="${x}" y1="142" x2="${x - 15}" y2="184"/>
      <line class="leg" x1="${x}" y1="142" x2="${x + 15}" y2="184"/>
      <line class="arm arm-l" x1="${x}" y1="${shoulder}" x2="${x}" y2="${shoulder + 38}" style="transform-origin:${x}px ${shoulder}px"/>
      <line class="arm arm-r" x1="${x}" y1="${shoulder}" x2="${x}" y2="${shoulder + 38}" style="transform-origin:${x}px ${shoulder}px"/>
      ${side === "them" ? `<path class="sash" d="M${x - 9},${headY + 22} L${x + 9},${headY + 22} L${x + 6},${headY + 32} L${x - 6},${headY + 32} Z"/>` : ""}
    </g>`;
  }

  /** The stage, with nobody talking yet. `label` names the opponent ("The Skeptic"). */
  function render(label) {
    return `<div class="cartoon" data-cartoon>
      <svg class="stage" viewBox="0 0 640 210" aria-hidden="true">
        <line class="floor" x1="20" y1="186" x2="620" y2="186"/>
        ${figure("you", 150)}
        ${figure("them", 490)}
        <text class="name" x="150" y="204">You</text>
        <text class="name" x="490" y="204">${esc(label)}</text>
      </svg>
      <div class="say say-you" hidden></div>
      <div class="say say-them" hidden></div>
      <p class="caption" hidden></p>
    </div>`;
  }

  function pose(fig, name, mouth) {
    if (!fig) return;
    const [l, r] = POSES[name] || POSES.idle;
    fig.querySelector(".arm-l").style.transform = `rotate(${l}deg)`;
    fig.querySelector(".arm-r").style.transform = `rotate(${r}deg)`;
    const head = fig.querySelector(".head");
    const x = Number(head.getAttribute("cx")) + (fig.dataset.side === "you" ? 2 : -2);
    const y = Number(head.getAttribute("cy"));
    fig.querySelector(".face").innerHTML = MOUTHS[mouth || "flat"](x, y);
  }

  /**
   * Shows one line. `line.who` is "them", "you" or "narrator"; `line.mood` (optional)
   * is how you look: "worried" when something of yours fell, "glad" or "beaten" at the end.
   */
  function play(el, line) {
    if (!el) return;
    const you = el.querySelector(".fig-you"), them = el.querySelector(".fig-them");
    const sayYou = el.querySelector(".say-you"), sayThem = el.querySelector(".say-them");
    const caption = el.querySelector(".caption");
    you.classList.toggle("sweating", line.mood === "worried" || line.mood === "beaten");
    if (line.who === "them") {
      pose(them, "pointLeft", "talk");
      pose(you, line.mood === "worried" ? "shrug" : "idle", line.mood === "worried" ? "frown" : "flat");
      sayThem.textContent = line.text;
      sayThem.hidden = false;
      sayYou.hidden = true;
    } else if (line.who === "you") {
      const youPose = line.mood === "glad" ? "cheer" : line.mood === "beaten" ? "slump" : "pointRight";
      pose(you, youPose, line.mood === "beaten" ? "frown" : line.mood === "glad" ? "smile" : "talk");
      pose(them, line.mood === "glad" ? "shrug" : "idle", line.mood === "beaten" ? "smile" : "flat");
      sayYou.textContent = line.text;
      sayYou.hidden = false;
      sayThem.hidden = true;
    } else {
      caption.textContent = line.text;
      caption.hidden = false;
      if (line.mood === "worried") pose(you, "shrug", "frown");
    }
  }

  /**
   * Adds your side of the argument to the engine's lines: a protest when a pillar is
   * knocked out or gives way, and a last word that depends on whether the tower stood.
   */
  function script(lines, outcome) {
    const out = [];
    let protested = false;
    for (const l of lines) {
      if (l.phase === 3) {
        out.push({ ...l, mood: outcome.toppled ? "beaten" : "glad" });
        out.push({
          phase: 3, who: "you", mood: outcome.toppled ? "beaten" : "glad",
          text: outcome.toppled ? "Back to the drawing board. I need better foundations." : "Still standing. Your move.",
        });
        continue;
      }
      const hurts = l.phase === 1 || (l.who === "narrator" && l.phase === 2);
      out.push({ ...l, mood: hurts ? "worried" : undefined });
      if (l.phase === 1 && !protested) {
        out.push({ phase: 1, who: "you", mood: "worried", text: "Hey, that one was holding up the roof!" });
        protested = true;
      }
    }
    return out;
  }

  root.Cartoon = { render, play, script };
})(typeof globalThis !== "undefined" ? globalThis : this);
