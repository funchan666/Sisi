import { createClient } from "npm:@supabase/supabase-js@2"

// The job is started by pg_cron. Only the server picks media keys and issues tickets.
Deno.serve(async request => {
  if (request.method !== "POST") return new Response(null, { status: 405 })
  const archive = request.headers.get("x-sisi-archive")
  const ticket = archive ?? request.headers.get("x-sisi-ticket")
  if (!ticket || !/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(ticket)) {
    return new Response(null, { status: 401 })
  }
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { autoRefreshToken: false, persistSession: false } })
  if (archive) {
    const {data,error} = await admin.rpc("sisi_archive",{code:archive})
    if (error || !Array.isArray(data)) return new Response(null,{status:403})
    let failed = false
    for (const key of data) {
      const result = await admin.storage.from("walks").copy(key,key,{destinationBucket:"walks-recovery"})
      if (result.error) failed = true
    }
    if (failed) await admin.rpc("sisi_signal",{topic_name:"archive"})
    return new Response(null,{status:failed?503:204})
  }
  const { data, error } = await admin.rpc("sisi_cleanup_batch", { ticket, finish: false })
  if (error || !Array.isArray(data)) return new Response(null, { status: 403 })
  if (data.length) {
    const { error: failed } = await admin.storage.from("walks").remove(data)
    if (failed) return new Response(null, { status: 503 })
    const recovery = await admin.storage.from("walks-recovery").remove(data)
    if (recovery.error) return new Response(null, { status: 503 })
    const { error: stale } = await admin.rpc("sisi_cleanup_batch", { ticket, finish: true })
    if (stale) return new Response(null, { status: 503 })
  }
  return new Response(null, { status: 204 })
})
