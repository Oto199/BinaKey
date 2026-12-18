import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

// BASE is "/BinaKey/" when published on GitHub Pages, "/" locally.
export default defineConfig({
  base: process.env.BASE ?? "/",
  plugins: [react()],
});
