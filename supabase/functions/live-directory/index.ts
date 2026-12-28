import { createClient } from "npm:@supabase/supabase-js@2"

const catalog = {
  "stage-amber.jpg": "stage-amber-82f2a5ed6751.jpg",
  "stage-amber.mp4": "stage-amber-fef4dad71e46.mp4",
  "stage-neon.jpg": "stage-neon-ec2e3982f5f5.jpg",
  "stage-neon.mp4": "stage-neon-d80c0d90b0ff.mp4"
}

Deno.serve(async request => {
  if (request.method !== "GET") return new Response(null, { status: 405 })
  const token = request.headers.get("Authorization")?.match(/^Bearer (.+)$/i)?.[1]
  if (!token) return new Response(null, { status: 401 })
  const client = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
    auth: { autoRefreshToken: false, persistSession: false }
  })
  const { data: { user }, error } = await client.auth.getUser(token)
  if (error || !user) return new Response(null, { status: 401 })
  return Response.json(catalog, { headers: { "Cache-Control": "no-store" } })
})
