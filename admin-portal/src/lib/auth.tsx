import { createContext, useContext, useEffect, useRef, useState, type ReactNode } from 'react';
import {
  createUserWithEmailAndPassword,
  onAuthStateChanged,
  signInWithEmailAndPassword,
  signOut,
  type User,
} from 'firebase/auth';
import { firebase } from './firebase';
import { createOwnerProfile, getProfile, isAdmin, storesOwnedBy } from './data';
import type { Store, UserProfile } from './types';

/**
 * Who the signed-in account is to the portal:
 * - admin: listed in admins/{uid}; manages everything.
 * - owner: a store-owner account linked to at least one store; runs those stores.
 * - pending: anyone else (a store owner not linked yet, or an admin not added yet).
 */
export type PortalRole = 'admin' | 'owner' | 'pending';

type AuthState = {
  user: User | null;
  role: PortalRole;
  profile: UserProfile | null;
  /** The stores this account runs (owners only). */
  ownedStores: Store[];
  loading: boolean;
  signIn: (email: string, password: string) => Promise<void>;
  signUp: (details: { email: string; password: string; name: string; phone: string }) => Promise<void>;
  signOut: () => Promise<void>;
  /** Looks up the role again, e.g. after an admin added this account somewhere. */
  recheck: () => Promise<void>;
};

const AuthContext = createContext<AuthState | null>(null);

type Access = { role: PortalRole; profile: UserProfile | null; ownedStores: Store[] };
const NO_ACCESS: Access = { role: 'pending', profile: null, ownedStores: [] };

async function lookUp(user: User): Promise<Access> {
  const [admin, profile] = await Promise.all([
    isAdmin(user.uid).catch(() => false),
    getProfile(user.uid).catch(() => null),
  ]);
  if (admin) return { role: 'admin', profile, ownedStores: [] };
  if (profile?.role === 'storeOwner') {
    const ownedStores = await storesOwnedBy(user.uid).catch(() => []);
    if (ownedStores.length > 0) return { role: 'owner', profile, ownedStores };
  }
  return { ...NO_ACCESS, profile };
}

export function AuthProvider({ children }: { children: ReactNode }) {
  const { auth } = firebase();
  const [user, setUser] = useState<User | null>(null);
  const [access, setAccess] = useState<Access>(NO_ACCESS);
  const [loading, setLoading] = useState(true);
  // Only the latest lookup may set the state (sign-up runs one while the auth listener runs another).
  const latest = useRef(0);

  const check = async (current: User | null) => {
    const run = ++latest.current;
    const found = current ? await lookUp(current) : NO_ACCESS;
    if (run === latest.current) setAccess(found);
  };

  useEffect(
    () =>
      onAuthStateChanged(auth, async (current) => {
        setLoading(true);
        setUser(current);
        await check(current);
        setLoading(false);
      }),
    [auth],
  );

  const value: AuthState = {
    user,
    ...access,
    loading,
    signIn: async (email, password) => {
      await signInWithEmailAndPassword(auth, email.trim(), password);
    },
    signUp: async ({ email, password, name, phone }) => {
      const credential = await createUserWithEmailAndPassword(auth, email.trim(), password);
      await createOwnerProfile(credential.user.uid, name, phone);
      await check(credential.user);
    },
    signOut: () => signOut(auth),
    recheck: () => check(auth.currentUser),
  };
  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth(): AuthState {
  const value = useContext(AuthContext);
  if (!value) throw new Error('useAuth outside AuthProvider');
  return value;
}

/** Firebase Auth error codes → short messages. */
export function authMessage(error: unknown): string {
  const code = (error as { code?: string })?.code ?? '';
  switch (code) {
    case 'auth/invalid-credential':
    case 'auth/wrong-password':
    case 'auth/user-not-found':
    case 'auth/invalid-email':
      return 'Wrong email or password.';
    case 'auth/email-already-in-use':
      return 'An account with this email already exists. Sign in instead.';
    case 'auth/weak-password':
      return 'Use a password of at least 8 characters.';
    case 'auth/network-request-failed':
      return "Can't reach Firebase. Check your connection.";
    default:
      return error instanceof Error ? error.message : 'Something went wrong.';
  }
}
