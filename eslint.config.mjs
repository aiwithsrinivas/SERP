// ESLint flat config for the workspace (GOVERNMENT_COMPLIANCE §3; CLAUDE.md coding standards).
import globals from 'globals';
import tseslint from 'typescript-eslint';

export default tseslint.config(
  {
    ignores: [
      '**/node_modules/**', '**/.next/**', '**/.turbo/**', '**/coverage/**', '**/next-env.d.ts',
      // Read-only inputs and the design prototype are not part of the platform code.
      'prototype/**', 'districts/**', 'data/**', 'docs/**',
      'tools/lgd-import/**', 'tools/read-xlsx/**', 'tools/staff-template/**',
      'tools/db-harness/vendor/**', 'tools/db-harness/.cache/**',
      // Local stand-in data and Playwright output (git-ignored).
      '.local/**', 'apps/portal/test-results/**', 'apps/portal/playwright-report/**',
      'apps/public-web/test-results/**', 'apps/public-web/playwright-report/**',
    ],
  },
  ...tseslint.configs.recommended,
  {
    files: ['**/*.{ts,tsx,mjs}'],
    languageOptions: { globals: { ...globals.node, ...globals.browser } },
    rules: {
      '@typescript-eslint/no-explicit-any': 'error',
      '@typescript-eslint/consistent-type-imports': ['error', { fixStyle: 'inline-type-imports' }],
      'no-restricted-syntax': [
        'error',
        {
          selector: "JSXAttribute[name.name='dangerouslySetInnerHTML']",
          message: 'dangerouslySetInnerHTML is allowed only for server-side sanitised CMS HTML (CLAUDE.md); add a reviewed exception.',
        },
      ],
    },
  },
  {
    // Public district sites carry the publishable key only and never touch the server-only db entry.
    files: ['apps/public-web/**/*.{ts,tsx}'],
    rules: {
      'no-restricted-imports': ['error', {
        paths: [{ name: '@serp/db/server', message: 'apps/public-web must never import the server-only db entry (secret key).' }],
        patterns: [{ group: ['@supabase/supabase-js/dist/*admin*'], message: 'No admin clients in public-web.' }],
      }],
      'no-restricted-properties': ['error',
        { object: 'process', property: 'env', message: 'Read environment through @serp/db parsePublicEnv (publishable values only).' },
      ],
    },
  },
);
