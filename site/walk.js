// Same local-calendar sequence as ColorQuest.
const colors = [
  [
    "Tangerine",
    "#FF702C",
    "Try a market crate, a café awning or a bicycle reflector."
  ],
  [
    "Pool blue",
    "#40BDE2",
    "Look up at windows that catch the sky."
  ],
  [
    "Tomato",
    "#EF4538",
    "Find a red mailbox, shop sign or paper bag."
  ],
  [
    "Ginkgo",
    "#FFCB27",
    "Look for yellow leaves, a raincoat or a painted curb."
  ],
  [
    "Jade",
    "#249980",
    "Try glazed tiles and old metal shutters."
  ],
  [
    "Guava",
    "#F985AB",
    "Look for flowers, a fruit stall or a passing umbrella."
  ],
  [
    "Cobalt",
    "#3456C9",
    "Try enamel signs or a blue door in the shade."
  ],
  [
    "Oat",
    "#E3C9A0",
    "Notice the warm stone underfoot."
  ],
  [
    "Wisteria",
    "#A58BDB",
    "Look for lilac on a poster or in a florist’s window."
  ],
  [
    "Pistachio",
    "#9EC764",
    "Find the light coming through a leaf."
  ],
  [
    "Clay",
    "#B75F42",
    "Try a chimney, a planter or an old brick lane."
  ],
  [
    "Slate",
    "#516375",
    "Check the blue cast of a shadow on concrete."
  ],
  [
    "Peach",
    "#FFAC7F",
    "Look at sunset reflections in shop windows."
  ],
  [
    "Lagoon",
    "#2BBBB7",
    "Find turquoise on a bike, a gate or painted lettering."
  ],
  [
    "Lemon",
    "#F4E247",
    "Try a bakery sign or a crate of citrus."
  ],
  [
    "Mulberry",
    "#9A325A",
    "Look for velvet seats or dark red blooms."
  ],
  [
    "Mint",
    "#9CDEC8",
    "Try an ice cream stand or an old café sign."
  ],
  [
    "Marine",
    "#204074",
    "Notice the deepest blue on an evening walk."
  ],
  [
    "Rose",
    "#D65E72",
    "Find a blush of rose on fabric or paint."
  ],
  [
    "Fern",
    "#498653",
    "Notice the plants growing through a fence."
  ],
  [
    "Apricot",
    "#FF9747",
    "Look for the glow of a paper lantern."
  ]
]
const date = new Date()
const localDay = Date.UTC(date.getFullYear(), date.getMonth(), date.getDate())
const day = (localDay - Date.UTC(2026,11,15)) / 86400000
let current = ((day % colors.length) + colors.length) % colors.length
const cover = document.querySelector('#cover')
const next = document.querySelector('#another')
function showColor() {
  const [name, hex, clue] = colors[current]
  const [r,g,b] = hex.slice(1).match(/../g).map(c=>parseInt(c,16)/255)
    .map(v=>v<=.04045?v/12.92:((v+.055)/1.055)**2.4)
  const luminance = .2126*r+.7152*g+.0722*b
  const light = luminance < .179
  cover.style.backgroundColor = hex
  cover.classList.toggle('light', light)
  cover.style.color = light ? '#fff' : luminance < .22 ? '#000' : 'var(--ink)'
  document.querySelector('#shade').textContent = name
  document.querySelector('#clue').textContent = clue
}
if (colors.length) {
  showColor()
  next.hidden = false
  document.querySelector('h1').setAttribute('aria-live','polite')
  next.addEventListener('click', () => {
    current = (current + 1) % colors.length
    showColor()
  })
}
