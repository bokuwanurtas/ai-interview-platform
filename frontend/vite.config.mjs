import { defineConfig } from 'vite';

export default defineConfig({
  server: {
    host: '127.0.0.1',
    strictPort: true,
    proxy: {
      '/api': process.env.BACKEND_URL ?? 'http://127.0.0.1:8080',
      '/actuator/health': process.env.BACKEND_URL ?? 'http://127.0.0.1:8080',
    },
  },
});
