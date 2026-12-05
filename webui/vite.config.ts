import { defineConfig } from 'vite';

export default defineConfig({
  base: './',
  build: {
    outDir: '../module/webroot',
    emptyOutDir: true,
    target: 'es2020'
  }
});
