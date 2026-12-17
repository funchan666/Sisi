// Supabase may return a session in the fragment. Keep credentials out of page history
// and sign in only inside the app, never through the public site.
(() => {
  const fragment = new URLSearchParams(location.hash.slice(1))
  const query = new URLSearchParams(location.search)
  const has = key => fragment.has(key) || query.has(key)
  if (!['access_token', 'refresh_token', 'code', 'error', 'error_code'].some(has)) return
  const failed = has('error') || has('error_code')
  history.replaceState(null, '', location.pathname)
  document.addEventListener('DOMContentLoaded', () => {
    document.getElementById('next-step').textContent = failed
      ? 'This link didn’t work. Open Sisi on your original iPhone or contact support below.'
      : 'Open Sisi on the iPhone you used to sign in. Starting a new device account won’t recover an earlier account.'
    document.getElementById('return').hidden = false
  })
})()
