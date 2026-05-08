import React from 'react';
import { alpha, createTheme, ThemeProvider as MuiThemeProvider } from '@mui/material/styles';
import CssBaseline from '@mui/material/CssBaseline';

const apple = {
  primary: '#0066cc',
  primaryFocus: '#0071e3',
  ink: '#1d1d1f',
  muted: '#7a7a7a',
  parchment: '#f5f5f7',
  hairline: '#e0e0e0',
  paper: '#ffffff',
  pearl: '#fafafc',
};

const fontStack = [
  '"SF Pro Text"',
  '"SF Pro Display"',
  'system-ui',
  '-apple-system',
  'BlinkMacSystemFont',
  'Inter',
  '"Noto Sans KR"',
  'sans-serif',
].join(',');

// Apple-inspired working-app theme for the NAS file manager.
const theme = createTheme({
  palette: {
    mode: 'light',
    primary: {
      main: apple.primary,
      dark: '#0055aa',
      light: apple.primaryFocus,
      contrastText: '#ffffff',
    },
    secondary: {
      main: apple.muted,
    },
    error: {
      main: '#d92d20',
    },
    success: {
      main: '#1f9d55',
    },
    warning: {
      main: '#b7791f',
    },
    background: {
      default: apple.parchment,
      paper: apple.paper,
    },
    text: {
      primary: apple.ink,
      secondary: apple.muted,
    },
    divider: apple.hairline,
    action: {
      hover: alpha(apple.primary, 0.06),
      selected: alpha(apple.primary, 0.1),
      focus: alpha(apple.primaryFocus, 0.18),
      disabled: alpha(apple.ink, 0.32),
      disabledBackground: alpha(apple.ink, 0.08),
    },
  },
  typography: {
    fontFamily: fontStack,
    h1: { fontWeight: 600, letterSpacing: 0 },
    h2: { fontWeight: 600, letterSpacing: 0 },
    h3: { fontWeight: 600, letterSpacing: 0 },
    h4: { fontWeight: 600, letterSpacing: 0 },
    h5: { fontWeight: 600 },
    h6: { fontWeight: 600 },
    body1: { fontSize: 17, lineHeight: 1.47, letterSpacing: 0 },
    body2: { fontSize: 14, lineHeight: 1.43, letterSpacing: 0 },
    caption: { fontSize: 12, lineHeight: 1.3, letterSpacing: 0 },
    button: {
      textTransform: 'none',
      fontWeight: 400,
      letterSpacing: 0,
    },
  },
  shape: {
    borderRadius: 8,
  },
  components: {
    MuiButton: {
      defaultProps: {
        disableElevation: true,
      },
      styleOverrides: {
        root: {
          borderRadius: 999,
          minHeight: 36,
          padding: '8px 16px',
          boxShadow: 'none',
          transition: 'background-color 140ms ease, border-color 140ms ease, color 140ms ease',
          '&:focus-visible': {
            outline: `2px solid ${apple.primaryFocus}`,
            outlineOffset: 2,
          },
        },
        contained: {
          boxShadow: 'none',
          '&:hover': {
            boxShadow: 'none',
            backgroundColor: apple.primaryFocus,
          },
        },
        outlined: {
          borderColor: alpha(apple.primary, 0.35),
          '&:hover': {
            borderColor: apple.primary,
            backgroundColor: alpha(apple.primary, 0.05),
          },
        },
        text: {
          '&:hover': {
            backgroundColor: alpha(apple.primary, 0.05),
          },
        },
      },
    },
    MuiIconButton: {
      styleOverrides: {
        root: {
          '&:focus-visible': {
            outline: `2px solid ${apple.primaryFocus}`,
            outlineOffset: 2,
          },
        },
      },
    },
    MuiOutlinedInput: {
      styleOverrides: {
        root: {
          backgroundColor: apple.paper,
          borderRadius: 999,
          '& .MuiOutlinedInput-notchedOutline': {
            borderColor: alpha(apple.ink, 0.12),
          },
          '&:hover .MuiOutlinedInput-notchedOutline': {
            borderColor: alpha(apple.primary, 0.45),
          },
          '&.Mui-focused .MuiOutlinedInput-notchedOutline': {
            borderColor: apple.primary,
            borderWidth: 1,
            boxShadow: `0 0 0 3px ${alpha(apple.primary, 0.14)}`,
          },
        },
        input: {
          color: apple.ink,
        },
      },
    },
    MuiChip: {
      styleOverrides: {
        root: {
          borderRadius: 999,
          fontWeight: 400,
          '&.MuiChip-clickable:focus-visible': {
            outline: `2px solid ${apple.primaryFocus}`,
            outlineOffset: 2,
          },
        },
        label: {
          overflow: 'hidden',
          textOverflow: 'ellipsis',
        },
      },
    },
    MuiAppBar: {
      styleOverrides: {
        root: {
          backgroundColor: alpha(apple.parchment, 0.86),
          color: apple.ink,
          borderBottom: `1px solid ${alpha(apple.ink, 0.1)}`,
          boxShadow: 'none',
          backdropFilter: 'saturate(180%) blur(18px)',
        },
      },
    },
    MuiPaper: {
      styleOverrides: {
        root: {
          backgroundImage: 'none',
        },
        outlined: {
          borderColor: apple.hairline,
        },
      },
    },
    MuiCard: {
      styleOverrides: {
        root: {
          border: `1px solid ${apple.hairline}`,
          boxShadow: 'none',
          backgroundImage: 'none',
        },
      },
    },
    MuiCssBaseline: {
      styleOverrides: {
        body: {
          backgroundColor: apple.parchment,
          color: apple.ink,
        },
      },
    },
  },
});

interface ThemeProviderProps {
  children: React.ReactNode;
}

export const AppThemeProvider: React.FC<ThemeProviderProps> = ({ children }) => {
  return (
    <MuiThemeProvider theme={theme}>
      <CssBaseline />
      {children}
    </MuiThemeProvider>
  );
};
