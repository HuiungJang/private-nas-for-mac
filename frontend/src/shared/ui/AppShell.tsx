import React from 'react';
import {
  AppBar,
  Badge,
  Box,
  Button,
  Drawer,
  IconButton,
  List,
  ListItemButton,
  ListItemText,
  Paper,
  Toolbar,
  Typography,
  useMediaQuery,
  useTheme,
} from '@mui/material';
import { alpha } from '@mui/material/styles';
import LogoutIcon from '@mui/icons-material/Logout';
import MenuIcon from '@mui/icons-material/Menu';
import TaskAltIcon from '@mui/icons-material/TaskAlt';
import { useLocation, useNavigate } from 'react-router-dom';
import { useAuthStore } from '@/entities/user/model/store';
import { useTaskCenterStore } from '@/shared/model/useTaskCenterStore';
import { TaskCenterPanel } from '@/shared/ui/TaskCenterPanel';

const drawerWidth = 220;

const navItems = [
  { label: 'Files', path: '/' },
  { label: 'Administration', path: '/admin' },
];

const getTitle = (pathname: string) => {
  if (pathname === '/admin') return 'Administration';
  return 'Files';
};

export const AppShell: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const theme = useTheme();
  const isMobile = useMediaQuery(theme.breakpoints.down('md'));
  const [open, setOpen] = React.useState(false);
  const location = useLocation();
  const navigate = useNavigate();
  const logout = useAuthStore((s) => s.logout);
  const tasks = useTaskCenterStore((s) => s.tasks);
  const runningCount = tasks.filter((t) => t.status === 'running').length;
  const successCount = tasks.filter((t) => t.status === 'success').length;
  const failedCount = tasks.filter((t) => t.status === 'failed').length;
  const [taskDockOpen, setTaskDockOpen] = React.useState(false);

  const drawer = (
    <Box sx={{ height: '100%', bgcolor: 'background.paper' }}>
      <Toolbar sx={{ minHeight: 56 }}>
        <Typography variant="subtitle1" sx={{ fontWeight: 600, letterSpacing: 0 }}>
          Private NAS
        </Typography>
      </Toolbar>
      <List sx={{ px: 1 }}>
        {navItems.map((item) => (
          <ListItemButton
            key={item.path}
            selected={location.pathname === item.path}
            onClick={() => {
              navigate(item.path);
              setOpen(false);
            }}
            sx={{
              borderRadius: 2,
              mb: 0.5,
              color: 'text.secondary',
              '&.Mui-selected': {
                bgcolor: alpha(theme.palette.primary.main, 0.1),
                color: 'primary.main',
                '&:hover': {
                  bgcolor: alpha(theme.palette.primary.main, 0.14),
                },
              },
            }}
          >
            <ListItemText
              primary={item.label}
              primaryTypographyProps={{ fontSize: 14, fontWeight: 600 }}
            />
          </ListItemButton>
        ))}
      </List>
    </Box>
  );

  return (
    <Box sx={{ display: 'flex', minHeight: '100vh', bgcolor: 'background.default' }}>
      {isMobile ? (
        <Drawer open={open} onClose={() => setOpen(false)}>
          {drawer}
        </Drawer>
      ) : (
        <Drawer
          variant="permanent"
          sx={{
            width: drawerWidth,
            flexShrink: 0,
            '& .MuiDrawer-paper': {
              width: drawerWidth,
              boxSizing: 'border-box',
              borderRight: `1px solid ${theme.palette.divider}`,
              boxShadow: 'none',
            },
          }}
        >
          {drawer}
        </Drawer>
      )}

      <Box sx={{ flex: 1, minWidth: 0 }}>
        <AppBar position="sticky" color="default" elevation={0}>
          <Toolbar sx={{ minHeight: 56, px: { xs: 1, sm: 2 } }}>
            {isMobile && (
              <IconButton
                edge="start"
                size="small"
                sx={{ mr: 1, flexShrink: 0 }}
                onClick={() => setOpen(true)}
                aria-label="Open navigation"
              >
                <MenuIcon />
              </IconButton>
            )}
            <Typography
              variant="h6"
              sx={{
                flexGrow: 1,
                minWidth: 0,
                overflow: 'hidden',
                textOverflow: 'ellipsis',
                whiteSpace: 'nowrap',
                fontWeight: 600,
                fontSize: 18,
              }}
            >
              {getTitle(location.pathname)}
            </Typography>
            <IconButton
              onClick={() => setTaskDockOpen((v) => !v)}
              size={isMobile ? 'small' : 'medium'}
              sx={{ display: { xs: 'none', sm: 'inline-flex' }, mr: { sm: 1 }, flexShrink: 0 }}
              aria-label="Toggle task center"
            >
              <Badge color="primary" badgeContent={runningCount}>
                <TaskAltIcon />
              </Badge>
            </IconButton>
            {isMobile ? (
              <IconButton
                aria-label="Logout"
                size="small"
                sx={{ flexShrink: 0 }}
                onClick={() => {
                  logout();
                  navigate('/login', { replace: true });
                }}
              >
                <LogoutIcon />
              </IconButton>
            ) : (
              <Button
                variant="outlined"
                size="small"
                onClick={() => {
                  logout();
                  navigate('/login', { replace: true });
                }}
              >
                Logout
              </Button>
            )}
          </Toolbar>
        </AppBar>

        <Box sx={{ p: { xs: 2, md: 3 } }}>{children}</Box>
      </Box>

      <Box
        sx={{
          position: 'fixed',
          right: 16,
          bottom: 16,
          zIndex: (t) => t.zIndex.drawer + 2,
          width: { xs: 'calc(100vw - 32px)', sm: 380 },
          maxWidth: '100vw',
        }}
      >
        <Paper
          elevation={0}
          sx={{
            borderRadius: 3,
            overflow: 'hidden',
            border: `1px solid ${alpha(theme.palette.text.primary, 0.1)}`,
            bgcolor: alpha(theme.palette.background.paper, 0.92),
            backdropFilter: 'saturate(180%) blur(18px)',
          }}
        >
          <Box
            sx={{
              px: 2,
              py: 1,
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'space-between',
              cursor: 'pointer',
            }}
            onClick={() => setTaskDockOpen((v) => !v)}
            role="button"
            tabIndex={0}
            onKeyDown={(event) => {
              if (event.key === 'Enter' || event.key === ' ') {
                event.preventDefault();
                setTaskDockOpen((v) => !v);
              }
            }}
          >
            <Box sx={{ display: 'flex', alignItems: 'center', gap: 1 }}>
              <TaskAltIcon fontSize="small" color="primary" />
              <Typography variant="body2" sx={{ fontWeight: 600 }}>
                Task Center
              </Typography>
            </Box>
            <Typography variant="caption" color="text.secondary">
              running {runningCount} · ok {successCount} · failed {failedCount}
            </Typography>
          </Box>
          {taskDockOpen && <TaskCenterPanel />}
        </Paper>
      </Box>
    </Box>
  );
};
