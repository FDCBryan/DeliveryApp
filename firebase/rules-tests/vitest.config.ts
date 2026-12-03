import { defineConfig } from 'vitest/config';

// Every test file shares one emulator and clears it, so run files one at a time.
export default defineConfig({
  test: { fileParallelism: false, testTimeout: 20000, hookTimeout: 30000 },
});
