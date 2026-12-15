import { createClient } from "npm:@supabase/supabase-js@2"

// The job is started by pg_cron. Only the server picks media keys and issues tickets.
Deno.serve(async request => {
  if (request.method !== "POST") return new Response(null, { status: 405 })
  const ticket = request.headers.get("x-sisi-ticket")
  if (!ticket || !/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(ticket)) {
    return new Response(null, { status: 401 })
  }
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { autoRefreshToken: false, persistSession: false } })
  const { data, error } = await admin.rpc("sisi_cleanup_batch", { ticket, finish: false })
  if (error || !Array.isArray(data)) return new Response(null, { status: 403 })
  if (data.length) {
    const { error: failed } = await admin.storage.from("walks").remove(data)
    if (failed) return new Response(null, { status: 503 })
    const { error: stale } = await admin.rpc("sisi_cleanup_batch", { ticket, finish: true })
    if (stale) return new Response(null, { status: 503 })
  }
  return new Response(null, { status: 204 })
})
