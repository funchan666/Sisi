import { createClient } from "npm:@supabase/supabase-js@2"

Deno.serve(async request => {
  if (request.method !== "POST") return new Response(null, {status:405})
  const token = request.headers.get("Authorization")?.match(/^Bearer (.+)$/)?.[1]
  if (!token) return new Response(null, {status:401})
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    {auth:{autoRefreshToken:false, persistSession:false}})
  const {data:{user}, error} = await admin.auth.getUser(token)
  if (error || !user) return new Response(null, {status:401})
  const bucket = admin.storage.from("walks")
  // Only folders belonging to the authenticated user. The caller cannot supply an ID or a path.
  async function clearFolder(path:string, depth:number): Promise<void> {
    if (depth > 1) throw new Error("Unexpected folder")
    for (;;) {
      const {data,error} = await bucket.list(path,{limit:100,offset:0})
      if (error || !data) throw new Error("List failed")
      if (!data.length) return
      const files = []
      for (const item of data) {
        const key = path + "/" + item.name
        if (item.id) files.push(key)
        else await clearFolder(key,depth+1)
      }
      if (files.length && (await bucket.remove(files)).error) throw new Error("Cleanup failed")
    }
  }
  try {
    await clearFolder(user.id,0)
    const removed = await admin.auth.admin.deleteUser(user.id)
    return new Response(null,{status:removed.error ? 409 : 204})
  } catch { return new Response(null,{status:503}) }
})
