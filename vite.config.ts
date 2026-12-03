import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

export default defineConfig({
  plugins: [react()],
  // Relative assets work for both GitHub Pages project sites and custom domains.
  base: './',
  build: {
    outDir: 'dist',
  },
});
