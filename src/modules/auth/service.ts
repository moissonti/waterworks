import { identifierSchema, onboardingSchema, otpCodeSchema } from "./schemas";
import { AuthError, type AuthRepository, type OtpChannel, type Profile, type Role } from "./types";

/** Where each role lands after signing in. */
export const HOME_BY_ROLE: Record<Role, string> = {
  buyer: "/buyer",
  shop_owner: "/shop",
  driver: "/driver",
  admin: "/admin",
};

export function homePathFor(profile: Profile | null): string {
  if (!profile || !profile.onboarded) return "/onboarding";
  return HOME_BY_ROLE[profile.role];
}

function firstIssue(result: { success: false; error: { issues: { message: string }[] } }) {
  return new AuthError(result.error.issues[0]?.message ?? "Invalid input");
}

/** Business rules for signing in and onboarding. Pure apart from the repository. */
export function createAuthService(repo: AuthRepository, channel: OtpChannel) {
  return {
    channel,

    /** Validates and normalises the email/phone, then sends a code. Returns the normalised value. */
    async requestCode(rawIdentifier: string): Promise<string> {
      const parsed = identifierSchema(channel).safeParse(rawIdentifier);
      if (!parsed.success) throw firstIssue(parsed);
      await repo.sendOtp(channel, parsed.data);
      return parsed.data;
    },

    /** Checks the code and returns where the user should go next. */
    async verifyCode(rawIdentifier: string, rawCode: string): Promise<string> {
      const id = identifierSchema(channel).safeParse(rawIdentifier);
      if (!id.success) throw firstIssue(id);
      const code = otpCodeSchema.safeParse(rawCode);
      if (!code.success) throw firstIssue(code);

      await repo.verifyOtp(channel, id.data, code.data);
      const userId = await repo.getCurrentUserId();
      if (!userId) throw new AuthError("Sign-in failed. Please try again.");
      return homePathFor(await repo.getProfile(userId));
    },

    /** One-time role choice after first sign-in. */
    async onboard(input: { role: unknown; fullName: unknown }): Promise<string> {
      const parsed = onboardingSchema.safeParse(input);
      if (!parsed.success) throw firstIssue(parsed);
      const profile = await repo.completeOnboarding(parsed.data.role, parsed.data.fullName);
      return homePathFor(profile);
    },

    /** The signed-in user's profile, or null if signed out. */
    async currentProfile(): Promise<Profile | null> {
      const userId = await repo.getCurrentUserId();
      return userId ? repo.getProfile(userId) : null;
    },

    signOut: () => repo.signOut(),
  };
}

export type AuthService = ReturnType<typeof createAuthService>;