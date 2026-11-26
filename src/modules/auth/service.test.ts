import { describe, expect, it } from "vitest";
import { createAuthService, homePathFor } from "./service";
import { AuthError, type AuthRepository, type Profile } from "./types";

/** In-memory fake: like EF Core's InMemory provider for your xUnit tests. */
function fakeRepo() {
  const calls: string[] = [];
  let profile: Profile | null = { id: "u1", role: "buyer", fullName: null, onboarded: false };

  const repo: AuthRepository = {
    async sendOtp(channel, identifier) {
      calls.push(`send:${channel}:${identifier}`);
    },
    async verifyOtp(_c, _i, code) {
      if (code !== "123456") throw new AuthError("That code is wrong or has expired. Request a new one.");
    },
    async getCurrentUserId() {
      return profile ? profile.id : null;
    },
    async getProfile() {
      return profile;
    },
    async completeOnboarding(role, fullName) {
      profile = { id: "u1", role, fullName, onboarded: true };
      return profile;
    },
    async signOut() {
      profile = null;
    },
  };
  return { repo, calls };
}

describe("requestCode", () => {
  it("normalises an email before sending", async () => {
    const { repo, calls } = fakeRepo();
    const auth = createAuthService(repo, "email");
    expect(await auth.requestCode("  Thandi@Example.COM ")).toBe("thandi@example.com");
    expect(calls).toEqual(["send:email:thandi@example.com"]);
  });

  it("normalises SA cellphone numbers to +27 format", async () => {
    const { repo, calls } = fakeRepo();
    const auth = createAuthService(repo, "phone");
    expect(await auth.requestCode("082 123 4567")).toBe("+27821234567");
    expect(calls).toEqual(["send:phone:+27821234567"]);
  });

  it("rejects an invalid email without calling the repository", async () => {
    const { repo, calls } = fakeRepo();
    const auth = createAuthService(repo, "email");
    await expect(auth.requestCode("not-an-email")).rejects.toThrow("valid email");
    expect(calls).toEqual([]);
  });
});

describe("verifyCode", () => {
  it("sends new users to onboarding", async () => {
    const auth = createAuthService(fakeRepo().repo, "email");
    expect(await auth.verifyCode("a@b.co", "123456")).toBe("/onboarding");
  });

  it("rejects a wrong code", async () => {
    const auth = createAuthService(fakeRepo().repo, "email");
    await expect(auth.verifyCode("a@b.co", "000000")).rejects.toThrow("wrong or has expired");
  });

  it("rejects a code that isn't digits", async () => {
    const auth = createAuthService(fakeRepo().repo, "email");
    await expect(auth.verifyCode("a@b.co", "12ab56")).rejects.toThrow("Enter the code");
  });
});

describe("onboard", () => {
  it("sends a shop owner to the shop dashboard", async () => {
    const auth = createAuthService(fakeRepo().repo, "email");
    expect(await auth.onboard({ role: "shop_owner", fullName: "Sipho" })).toBe("/shop");
  });

  it("refuses the admin role", async () => {
    const auth = createAuthService(fakeRepo().repo, "email");
    await expect(auth.onboard({ role: "admin", fullName: "Sneaky" })).rejects.toThrow("Choose how");
  });
});

describe("homePathFor", () => {
  it("routes each role to its own area", () => {
    const base = { id: "u", fullName: "X", onboarded: true };
    expect(homePathFor({ ...base, role: "buyer" })).toBe("/buyer");
    expect(homePathFor({ ...base, role: "driver" })).toBe("/driver");
    expect(homePathFor({ ...base, role: "admin" })).toBe("/admin");
    expect(homePathFor(null)).toBe("/onboarding");
  });
});