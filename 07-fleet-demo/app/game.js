// Memory game. Runs only in the browser: no backend and nothing saved.
"use strict";

// 24 faces, enough for the largest level. Each level picks a random subset.
const FACES = [
  ["🐳", "whale"], ["🐙", "octopus"], ["🚀", "rocket"], ["📦", "package"],
  ["🔒", "lock"], ["🔑", "key"], ["🔥", "fire"], ["🐛", "bug"],
  ["🤖", "robot"], ["🐧", "penguin"], ["🐍", "snake"], ["🦀", "crab"],
  ["💾", "floppy disk"], ["🧪", "test tube"], ["🔧", "wrench"], ["📈", "chart"],
  ["🚨", "alarm light"], ["🧱", "brick"], ["🌐", "globe"], ["🔋", "battery"],
  ["💡", "light bulb"], ["🧲", "magnet"], ["🎯", "target"], ["🐝", "bee"],
];

// wide = landscape screens, tall = portrait screens, as [columns, rows].
const LEVELS = {
  easy:   { pairs: 8,  wide: [4, 4], tall: [4, 4] },
  medium: { pairs: 16, wide: [8, 4], tall: [4, 8] },
  hard:   { pairs: 24, wide: [8, 6], tall: [6, 8] },
};

const FLIP_BACK_MS = 900;

const $ = (id) => document.getElementById(id);
const board = $("board");

let totalPairs, found, moves, first, locked, startedAt, clock, flipBack;

// Fisher-Yates: every order is equally likely.
function shuffle(items) {
  const a = [...items];
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}

function elapsed() {
  const s = startedAt ? Math.floor((Date.now() - startedAt) / 1000) : 0;
  return String(Math.floor(s / 60)).padStart(2, "0") + ":" + String(s % 60).padStart(2, "0");
}

function showStats() {
  $("moves").textContent = moves;
  $("time").textContent = elapsed();
  $("pairs").textContent = found + "/" + totalPairs;
}

// Shows or hides a card and keeps its screen reader label in step.
function setOpen(card, open) {
  card.classList.toggle("open", open);
  const what = open ? card.dataset.name : "hidden";
  card.setAttribute("aria-label", "Card " + card.dataset.position + ", " + what);
}

function makeCard([emoji, name], index) {
  const card = document.createElement("button");
  card.type = "button";
  card.className = "card";
  card.dataset.name = name;
  card.dataset.position = index + 1;
  card.innerHTML =
    '<span class="inner" aria-hidden="true">' +
    '<span class="face back"></span><span class="face front">' + emoji + "</span></span>";
  card.addEventListener("click", () => flip(card));
  setOpen(card, false);
  return card;
}

function newGame() {
  const level = LEVELS[$("level").value];

  // Cancel timers of the previous game, so they cannot touch the new board.
  clearInterval(clock);
  clearTimeout(flipBack);

  totalPairs = level.pairs;
  found = 0;
  moves = 0;
  first = null;
  locked = false;
  startedAt = null;

  const faces = shuffle(FACES).slice(0, totalPairs);
  board.replaceChildren(...shuffle([...faces, ...faces]).map(makeCard));
  [["wide", level.wide], ["tall", level.tall]].forEach(([shape, [cols, rows]]) => {
    board.style.setProperty("--cols-" + shape, cols);
    board.style.setProperty("--rows-" + shape, rows);
  });
  showStats();
}

function flip(card) {
  // Ignore clicks while a wrong pair is still shown, and on cards that are already open.
  if (locked || card.classList.contains("open")) return;

  if (!startedAt) {
    startedAt = Date.now();
    clock = setInterval(showStats, 500);
  }
  setOpen(card, true);

  if (!first) {
    first = card;
    return;
  }

  const other = first;
  first = null;
  moves++;

  if (other.dataset.name === card.dataset.name) {
    [other, card].forEach((c) => {
      c.classList.add("matched");
      c.setAttribute("aria-disabled", "true");
    });
    found++;
  } else {
    locked = true;
    flipBack = setTimeout(() => {
      setOpen(other, false);
      setOpen(card, false);
      locked = false;
    }, FLIP_BACK_MS);
  }

  showStats();

  if (found === totalPairs) {
    clearInterval(clock);
    $("summary").textContent = totalPairs + " pairs in " + moves + " moves, time " + elapsed() + ".";
    $("win").returnValue = "";
    $("win").showModal();
  }
}

$("restart").addEventListener("click", newGame);
$("level").addEventListener("change", newGame);
$("win").addEventListener("close", () => {
  if ($("win").returnValue === "again") newGame();
});

newGame();
