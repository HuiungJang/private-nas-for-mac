import type { ButtonProps } from '@mui/material';
import { Button, styled } from '@mui/material';
import { alpha } from '@mui/material/styles';

interface IOSButtonProps extends Omit<ButtonProps, 'variant'> {
  variant?: 'contained' | 'outlined' | 'text' | 'tonal';
}

interface StyledButtonProps {
  appVariant?: 'tonal';
}

const StyledButton = styled(Button, {
  shouldForwardProp: (prop) => prop !== 'appVariant',
})<StyledButtonProps>(({ theme, appVariant }) => ({
  borderRadius: 999,
  textTransform: 'none',
  fontSize: '14px',
  fontWeight: 400,
  padding: '8px 16px',
  boxShadow: 'none',
  transition: 'background-color 140ms ease, border-color 140ms ease, color 140ms ease',

  '&:active': {
    transform: 'scale(0.98)',
  },

  ...(appVariant === 'tonal' && {
    backgroundColor: alpha(theme.palette.primary.main, 0.08),
    color: theme.palette.text.primary,
    border: `1px solid ${alpha(theme.palette.primary.main, 0.16)}`,
    '&:hover': {
      backgroundColor: alpha(theme.palette.primary.main, 0.12),
    },
  }),
}));

export const IOSButton = ({ variant, ...props }: IOSButtonProps) => {
  const appVariant = variant === 'tonal' ? 'tonal' : undefined;
  const muiVariant: ButtonProps['variant'] = variant === 'tonal' ? 'contained' : variant;
  return <StyledButton disableElevation {...props} appVariant={appVariant} variant={muiVariant} />;
};
