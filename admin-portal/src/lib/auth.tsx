import { createContext, useContext, useEffect, useState, type ReactNode } from 'react';
import {
  createUserWithEmailAndPassword,
  onAuthStateChanged,
  signInWithEmailAndPassword,
  signOut,
  type User,
} from 'firebase/auth';
import { firebase } from './firebase';
import { isAdmin } from './data';

type AuthState = {
  user: User | null;
  admin: boolean;
  loading: boolean;
  signIn: (email: string, password: string) => Promise<void>;
  signUp: (email: string, password: string) => Promise<void>;
  signOut: () => Promise<void>;
  recheckAdmin: () => Promise<void>;
};

const AuthContext = createContext<AuthState | null>(null);

export function AuthProvider({ children }: { children: ReactNode }) {
  const { auth } = firebase();
  const [user, setUser] = useState<User | null>(null);
  const [admin, setAdmin] = useState(false);
  const [loading, setLoading] = useState(true);

  const check = async (current: User | null) => {
    setAdmin(current ? await isAdmin(current.uid).catch(() => false) : false);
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
    admin,
    loading,
    signIn: async (email, password) => {
      await signInWithEmailAndPassword(auth, email.trim(), password);
    },
    signUp: async (email, password) => {
      await createUserWithEmailAndPassword(auth, email.trim(), password);
    },
    signOut: () => signOut(auth),
    recheckAdmin: () => check(auth.currentUser),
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
