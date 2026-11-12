import React from 'react';
import { StatusBar } from 'react-native';
import { FontDisplay, useFonts } from 'expo-font';
import { Stack } from 'expo-router';
import { AuthProvider } from '../src/auth/AuthProvider';
import { ThemeProvider, colors, lightTheme } from '../src/theme';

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
        <Stack
          screenOptions={{
            headerShown: false,
            contentStyle: { backgroundColor: colors.background },
          }}
        />
      </AuthProvider>
    </ThemeProvider>
  );
}
