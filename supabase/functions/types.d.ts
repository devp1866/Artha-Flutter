// Ambient declarations for Deno runtime & URL imports in Supabase Edge Functions.
// Resolves IDE TypeScript diagnostics when the Deno VS Code extension is not active.

declare module 'https://*' {
  export const serve: (handler: (req: Request) => Promise<Response> | Response) => void;
  export const createClient: (supabaseUrl: string, supabaseKey: string, options?: any) => any;
  const content: any;
  export default content;
}

declare namespace Deno {
  export interface Env {
    get(key: string): string | undefined;
    set(key: string, value: string): void;
    has(key: string): boolean;
  }
  export const env: Env;
}

