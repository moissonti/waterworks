import { z } from "zod";

const publicEnvSchema = z.object({
  NEXT_PUBLIC_SUPABASE_URL: z.url(),
  NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: z.string().min(20),
  // How users sign in. Switch to "phone" once Twilio Verify is set up in Supabase.
  NEXT_PUBLIC_AUTH_CHANNEL: z.enum(["email", "phone"]).default("email"),
});

// Next.js only inlines NEXT_PUBLIC_ vars when written out in full like this
const parsed = publicEnvSchema.safeParse({
  NEXT_PUBLIC_SUPABASE_URL: process.env.NEXT_PUBLIC_SUPABASE_URL,
  NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY,
  NEXT_PUBLIC_AUTH_CHANNEL: process.env.NEXT_PUBLIC_AUTH_CHANNEL,
});

if (!parsed.success) {
  console.error("Invalid environment variables:", z.flattenError(parsed.error).fieldErrors);
  throw new Error("Invalid environment variables. Check .env.local against .env.example");
}

export const env = parsed.data;