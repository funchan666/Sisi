import { createClient } from "npm:@supabase/supabase-js@2"

const uuid = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i
Deno.serve(async request => {
  const reply = (status: number, data: unknown = {}) =>
    Response.json(data, { status, headers: { "Cache-Control":"no-store" } })
  if (request.method !== "POST") return reply(405)
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    {auth:{autoRefreshToken:false, persistSession:false}})
  async function erase(mode:string, code:string, subject?:string) {
    const {data,error} = await admin.rpc("sisi_erase", {mode, code, subject})
    if (error || !data) throw Error("erasure unavailable")
    return data
  }
  const ticket = request.headers.get("x-sisi-ticket")
  if (!ticket) {
    const input = await request.json().catch(() => null)
    if (!input) return reply(400)
    if (input.status && uuid.test(input.status)) {
      return reply(200, await erase("status",input.status))
    }
    const token = request.headers.get("Authorization")?.match(/^Bearer (.+)$/i)?.[1]
    if (!token) return reply(401)
    const {data:{user}, error} = await admin.auth.getUser(token)
    if (error || !user) return reply(401)
    const code = input.receipt ?? crypto.randomUUID()
    if (!uuid.test(code)) return reply(400)
    return reply(202, await erase("begin",code,user.id))
  }
  if (!uuid.test(ticket)) return reply(403)
  const job = await erase("claim",ticket).catch(() => null)
  if (!job || !uuid.test(job.member)) return reply(403)
  try {
    // The DB issues one ticket per attempt. No path or user ID comes from the HTTP body.
    for (const name of ["walks","walks-recovery"]) {
      const bucket = admin.storage.from(name)
      let remaining = 60
      async function clear(path:string, depth:number):Promise<void> {
        if (depth > 1) throw Error("unexpected path")
        while (--remaining >= 0) {
          const {data,error} = await bucket.list(path,{limit:100})
          if (error || !data) throw Error("list failed")
          if (!data.length) return
          const files:string[] = []
          for (const item of data) {
            if (!/^[a-z0-9.-]+$/.test(item.name) || item.name.startsWith(".")) throw Error("invalid key")
            const key = path + "/" + item.name
            if (item.id) files.push(key)
            else await clear(key,depth+1)
          }
          if (files.length && (await bucket.remove(files)).error) throw Error("cleanup failed")
        }
        throw Error("continue next batch")
      }
      await clear(job.member,0)
    }
    const {error} = await admin.auth.admin.deleteUser(job.member)
    if (error && error.status !== 404 && error.code !== "user_not_found") throw Error("retry auth")
    return reply(200,await erase("complete",job.receipt,job.member))
  } catch {
    await admin.rpc("sisi_signal",{topic_name:"erasure"})
    return reply(503)
  }
})
