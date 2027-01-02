import path from "node:path";
import type { NextConfig } from "next";

// Initialize the OpenNext Cloudflare dev shim so `getCloudflareContext()` works
// during `next dev`. No-op in production builds.
import { initOpenNextCloudflareForDev } from "@opennextjs/cloudflare";
initOpenNextCloudflareForDev();

const nextConfig: NextConfig = {
  reactStrictMode: true,
  // Innloggingen er fjernet; gamle bokmerker skal ikke treffe /host/[id] med
  // «login» som id.
  async redirects() {
    return ["/host", "/host/login"].map((source) => ({ source, destination: "/", permanent: false }));
  },
  // Pin the workspace root: a stray parent lockfile (the SundaySuite repos share
  // a parent dir) would otherwise be auto-selected and break output tracing.
  turbopack: {
    root: path.join(__dirname),
  },
  // Load-bearing, see docs/DECISIONS.md ADR-001: `typescript` is the TS 6 compat
  // package (no `bin.tsc`), so Next must type-check via the in-process API.
  experimental: {
    useTypeScriptCli: false,
  },
};

export default nextConfig;
