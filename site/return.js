(() => {
  const fragment = new URLSearchParams(location.hash.slice(1))
  const query = new URLSearchParams(location.search)
  const has = key => fragment.has(key) || query.has(key)
  if (!['access_token', 'refresh_token', 'code', 'error', 'error_code'].some(has)) return
  const failed = has('error') || has('error_code')
  const recovery = fragment.get('type') === 'recovery'
  let token = recovery && !failed ? fragment.get('access_token') : null
  history.replaceState(null, '', location.pathname)
  fragment.delete('access_token')
  fragment.delete('refresh_token')
  document.addEventListener('DOMContentLoaded', async () => {
    const section = document.getElementById('return')
    const status = document.getElementById('next-step')
    const form = document.getElementById('reset')
    const password = document.getElementById('password')
    const confirmation = document.getElementById('repeat')
    const button = form.querySelector('button')
    section.hidden = false
    const expired = 'This link can’t be used. Request a new link in Sisi or contact support below.'
    if (!token) {
      status.textContent = failed || recovery ? expired : 'Return to Sisi. Finish linking in Me or sign in with your email and password.'
      return
    }
    const send = (path, method, body) => fetch('https://pwkzbusigaucjgygybro.supabase.co/auth/v1/' + path, {
      method, body: body && JSON.stringify(body), credentials: 'omit', cache: 'no-store', redirect: 'error',
      headers: { apikey: 'sb_publishable_2cdcJ5v3kthZl17OiDN7MA_mnUPVubG', Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
      signal: AbortSignal.timeout(15000)
    })
    const clear = () => {
      token = null
      form.reset()
      form.hidden = true
    }
    window.addEventListener('pagehide', () => {
      if (token) status.textContent = expired
      clear()
    }, { once: true })
    status.textContent = 'Checking your password link…'
    try {
      const result = await send('user', 'GET')
      if (!result.ok) throw new Error()
      const owner = await result.json()
      if (!token || !owner.email || owner.is_anonymous) throw new Error()
      section.querySelector('h2').textContent = 'New password'
      document.getElementById('address').textContent = owner.email
      status.textContent = 'Check that this is your account before continuing.'
      form.hidden = false
    } catch {
      clear()
      status.textContent = expired
      return
    }
    form.addEventListener('submit', async event => {
      event.preventDefault()
      if (!token || button.disabled) return
      if (password.value !== confirmation.value) {
        status.textContent = 'The passwords don’t match.'
        confirmation.focus()
        return
      }
      button.disabled = true
      status.textContent = 'Updating your password…'
      try {
        const result = await send('user', 'PUT', { password: password.value })
        if (result.ok) {
          send('logout?scope=local', 'POST').catch(() => {})
          clear()
          status.textContent = 'Password changed. Open Sisi and sign in with your email and new password.'
        } else if (result.status === 401 || result.status === 403) {
          clear()
          status.textContent = expired
        } else {
          status.textContent = result.status === 429 ? 'Wait a minute before trying again.' : 'Try a different password with at least 8 characters.'
        }
      } catch {
        status.textContent = 'Couldn’t confirm the change. Check your connection and try signing in before requesting a new link.'
      } finally {
        button.disabled = false
      }
    })
  }, { once: true })
})()
