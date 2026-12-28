const endings = [
  'A pigeon takes a bow. The crowd asks for an encore.',
  'Your ex starts a slow clap. Nobody joins in.',
  'The hologram freezes in the middle of a wink.'
]
const options = document.querySelectorAll('#sample button')
const result = document.querySelector('#ending')
options.forEach((button, index) => {
  button.addEventListener('click', () => {
    options.forEach(item => item.setAttribute('aria-pressed', String(item === button)))
    result.textContent = endings[index]
  })
})
document.querySelector('#sample').hidden = false
