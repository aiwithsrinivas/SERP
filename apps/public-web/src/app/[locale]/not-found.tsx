import { NotFoundBody } from '@/components/not-found-body';

// 404 for unknown districts, unknown pages and unpublished content: never a default district (ADR-24).
export default function NotFound() {
  return <NotFoundBody />;
}
