(() => {
  const fragment = new URLSearchParams(location.hash.slice(1))
  const query = new URLSearchParams(location.search)
  const has = key => fragment.has(key) || query.has(key)
  if (!['access_token', 'refresh_token', 'code', 'error', 'error_code'].some(has)) return
  const failed = has('error') || has('error_code')
  history.replaceState(null, '', location.pathname)
  document.addEventListener('DOMContentLoaded', () => {
    document.getElementById('next-step').textContent = failed
      ? 'This link didn’t work. Open Sisi and try again or contact support below.'
      : 'Open Sisi and sign in with your email and password when available. One tap creates a separate account.'
    document.getElementById('return').hidden = false
  })
})()
