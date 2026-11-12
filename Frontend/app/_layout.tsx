import React from 'react';
import { Platform, StatusBar } from 'react-native';
import { FontDisplay, useFonts } from 'expo-font';
import { Stack } from 'expo-router';
import { AuthProvider } from '../src/auth/AuthProvider';
import { resolveStackTransitionMode } from '../src/motion/specs';
import { ThemeProvider, colors, lightTheme, motion, useReducedMotion } from '../src/theme';

function RootNavigator() {
  const prefersReducedMotion = useReducedMotion();
  return (
    <Stack
      screenOptions={{
        headerShown: false,
        animation: resolveStackTransitionMode(Platform.OS, prefersReducedMotion),
        animationDuration: motion.resolveDuration(motion.duration.standard, prefersReducedMotion),
        contentStyle: { backgroundColor: colors.background },
      }}
    />
  );
}

export default function RootLayout() {
  const [fontsLoaded] = useFonts([
    {
      fontFamily: 'Inter',
      fontDefinitions: [
        {
          path: require('../assets/brand/Inter.ttf'),
          weight: '100 900',
          display: FontDisplay.SWAP,
        },
      ],
    },
  ]);

  return (
    <ThemeProvider theme={lightTheme} fontsLoaded={fontsLoaded}>
      <StatusBar barStyle="dark-content" />
      <AuthProvider>
        <RootNavigator />
      </AuthProvider>
    </ThemeProvider>
  );
}
