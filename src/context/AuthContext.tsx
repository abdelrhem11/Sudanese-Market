import { createContext, useCallback, useContext, useEffect, useMemo, useState, type ReactNode } from 'react';
import type { Session, User } from '@supabase/supabase-js';
import { supabase, isSupabaseConfigured } from '../lib/supabase';

interface AuthState {
  user: User | null;
  session: Session | null;
  roles: string[];
  permissions: string[];
  loading: boolean;
  configured: boolean;
  isStaff: boolean;
  hasPermission: (perm: string) => boolean;
  refreshRoles: () => Promise<void>;
  signOut: () => Promise<void>;
}

const AuthContext = createContext<AuthState>({
  user: null, session: null, roles: [], permissions: [], loading: true,
  configured: isSupabaseConfigured, isStaff: false,
  hasPermission: () => false, refreshRoles: async () => {}, signOut: async () => {},
});

export function AuthProvider({ children }: { children: ReactNode }) {
  const [session, setSession] = useState<Session | null>(null);
  const [roles, setRoles] = useState<string[]>([]);
  const [permissions, setPermissions] = useState<string[]>([]);
  const [loading, setLoading] = useState(true);

  const loadRoles = useCallback(async (userId: string | undefined) => {
    if (!supabase || !userId) { setRoles([]); setPermissions([]); return; }
    const [rolesRes, permsRes] = await Promise.all([
      supabase.from('user_roles').select('role').eq('user_id', userId),
      supabase.rpc('my_permissions'),
    ]);
    setRoles((rolesRes.data ?? []).map((r: { role: string }) => r.role));
    setPermissions(Array.isArray(permsRes.data) ? (permsRes.data as string[]) : []);
  }, []);

  const ensureProfile = useCallback(async (user: User) => {
    if (!supabase) return;
    const { data } = await supabase.from('profiles').select('id').eq('user_id', user.id).maybeSingle();
    if (!data) {
      await supabase.from('profiles').insert({
        user_id: user.id,
        email: user.email ?? null,
        full_name: (user.user_metadata?.full_name as string | undefined) ?? null,
        phone: (user.user_metadata?.phone as string | undefined) ?? null,
      });
    }
  }, []);

  useEffect(() => {
    if (!supabase) { setLoading(false); return; }
    let mounted = true;
    supabase.auth.getSession().then(async ({ data }) => {
      if (!mounted) return;
      setSession(data.session);
      if (data.session?.user) {
        await ensureProfile(data.session.user);
        await loadRoles(data.session.user.id);
      }
      setLoading(false);
    });
    const { data: listener } = supabase.auth.onAuthStateChange(async (_event, newSession) => {
      setSession(newSession);
      if (newSession?.user) {
        await ensureProfile(newSession.user);
        await loadRoles(newSession.user.id);
      } else {
        setRoles([]); setPermissions([]);
      }
      setLoading(false);
    });
    return () => { mounted = false; listener.subscription.unsubscribe(); };
  }, [ensureProfile, loadRoles]);

  const value = useMemo<AuthState>(() => ({
    user: session?.user ?? null,
    session,
    roles,
    permissions,
    loading,
    configured: isSupabaseConfigured,
    isStaff: roles.some((r) => r !== 'customer' && r !== 'seller'),
    hasPermission: (perm: string) => permissions.includes(perm),
    refreshRoles: () => loadRoles(session?.user?.id),
    signOut: async () => { await supabase?.auth.signOut(); },
  }), [session, roles, permissions, loading, loadRoles]);

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth(): AuthState {
  return useContext(AuthContext);
}
