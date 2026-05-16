// Type declarations for Deno runtime
// These are provided by Deno at runtime, but needed for IDE type checking

declare const Deno: {
  env: {
    get(key: string): string | undefined;
  };
};

