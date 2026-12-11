(function () {
  var track = document.querySelector("[data-passos]");
  if (!track) return;
  var slides = Array.prototype.slice.call(track.children);
  var total = slides.length;
  if (!total) return;
  var label = document.querySelector("[data-passos-contador]");
  var dots = document.querySelector("[data-passos-dots]");
  var prev = document.querySelector("[data-passos-prev]");
  var next = document.querySelector("[data-passos-next]");
  var index = 0;
  var reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  if (dots) {
    for (var n = 0; n < total; n += 1) {
      dots.appendChild(document.createElement("span"));
    }
  }

  function paint(i) {
    index = i;
    if (label) label.textContent = i + 1 + " de " + total;
    if (!dots) return;
    var marks = dots.querySelectorAll("span");
    for (var n = 0; n < marks.length; n += 1) {
      marks[n].classList.toggle("is-on", n === i);
    }
  }

  function nearest() {
    var origin = track.getBoundingClientRect().left;
    var best = 0;
    var bestDelta = Infinity;
    for (var i = 0; i < slides.length; i += 1) {
      var delta = Math.abs(slides[i].getBoundingClientRect().left - origin);
      if (delta < bestDelta) {
        bestDelta = delta;
        best = i;
      }
    }
    paint(best);
  }

  function go(i) {
    var slide = slides[Math.max(0, Math.min(total - 1, i))];
    if (!slide) return;
    var left =
      slide.getBoundingClientRect().left -
      track.getBoundingClientRect().left +
      track.scrollLeft;
    track.scrollTo({ left: left, behavior: reduce ? "auto" : "smooth" });
  }

  track.addEventListener("scroll", nearest, { passive: true });
  if (prev) {
    prev.addEventListener("click", function () {
      go(index - 1);
    });
  }
  if (next) {
    next.addEventListener("click", function () {
      go(index + 1);
    });
  }
  paint(0);
})();
