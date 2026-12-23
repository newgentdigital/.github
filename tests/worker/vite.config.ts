import { cloudflare } from "@cloudflare/vite-plugin";
import { defineConfig } from "vite";

if (process.env.CLOUDFLARE_API_TOKEN) {
  throw new Error("The build can read the Cloudflare token.");
}

export default defineConfig({ plugins: [cloudflare()] });
