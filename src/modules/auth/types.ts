// Shared types for the auth module.

export type Role = "buyer" | "shop_owner" | "driver" | "admin";

/** Roles a user may pick for themselves. Admin is assigned in the database only. */
export type SelfAssignableRole = Exclude<Role, "admin">;

export type OtpChannel = "email" | "phone";

export type Profile = {
  id: string;
  role: Role;
  fullName: string | null;
  onboarded: boolean;
};

/**
 * What the service needs from the data layer.
 * The real one talks to Supabase; tests pass in a fake.
 */
export interface AuthRepository {
  sendOtp(channel: OtpChannel, identifier: string): Promise<void>;
  verifyOtp(channel: OtpChannel, identifier: string, code: string): Promise<void>;
  getCurrentUserId(): Promise<string | null>;
  getProfile(userId: string): Promise<Profile | null>;
  completeOnboarding(role: SelfAssignableRole, fullName: string): Promise<Profile>;
  signOut(): Promise<void>;
}

/** Errors the UI is allowed to show to users. */
export class AuthError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "AuthError";
  }
}