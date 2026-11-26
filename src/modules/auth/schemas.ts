import { z } from "zod";
import type { OtpChannel } from "./types";

// South African mobile: 0821234567, 27821234567 or +27821234567
const saMobile = z
  .string()
  .trim()
  .transform((v) => v.replace(/[\s-]/g, ""))
  .refine((v) => /^(\+27|27|0)[6-8]\d{8}$/.test(v), "Enter a valid SA cellphone number")
  .transform((v) => "+27" + v.replace(/^(\+27|27|0)/, ""));

const email = z.string().trim().toLowerCase().pipe(z.email("Enter a valid email address"));

/** The thing we send the code to: an email or a phone number, depending on the channel. */
export function identifierSchema(channel: OtpChannel) {
  return channel === "email" ? email : saMobile;
}

// Supabase OTP length is configurable (6 by default), so accept 6 to 10 digits.
export const otpCodeSchema = z
  .string()
  .trim()
  .regex(/^\d{6,10}$/, "Enter the code from your message");

export const onboardingSchema = z.object({
  role: z.enum(["buyer", "shop_owner", "driver"], "Choose how you'll use WaterWorks"),
  fullName: z.string().trim().min(2, "Enter your name").max(80),
});