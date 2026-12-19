import type { CapacitorConfig } from '@capacitor/core';

const config: CapacitorConfig = {
  appId: 'co.ke.sokolink',
  appName: 'SokoLink',
  webDir: 'dist',
  server: {
    androidScheme: 'https',
  },
};

export default config;
