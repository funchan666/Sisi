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
      ? 'This link didn’t work. Sign in with your email and password in Sisi or contact support below.'
      : 'Open Sisi on your iPhone, tap Account and sign in with your email and password.'
    document.getElementById('return').hidden = false
  })
})()
