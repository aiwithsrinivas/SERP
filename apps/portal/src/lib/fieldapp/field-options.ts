import type { FormDefinition } from '@serp/db/forms';
import type { SubjectType } from '@serp/db/field';

/**
 * What the phone's Record a visit, Send a report and My tasks screens receive from the server (rendered into the page, which
 * the service worker keeps for use without signal). Client-safe; no names of people (MOBILE_ARCHITECTURE §6 "Privacy").
 */

/** A place the user may work at: their assignment's own unit and, for a mandal or the district, the units below it. */
export interface PlaceOption {
  id: string;
  name: string;
  level: string;
}

/** A visit or report subject (IFC cluster, CHC centre, project unit) readable by the user. */
export interface SubjectChoice {
  type: SubjectType;
  id: string;
  name: string;
  place: string;
}

/** A published form the user may send from the phone (field reports; IFC consolidation stays in the portal). */
export interface PhoneForm {
  formKey: string;
  versionId: string;
  title: string;
  description: string | null;
  isSample: boolean;
  definition: FormDefinition;
}

/** One of the user's open tasks for the Today card. */
export interface PhoneTask {
  id: string;
  title: string;
  dueOn: string;
  bucket: string;
  status: string;
  place: string;
  /** Form whose report closes the task ("Send the report"); null for a task marked done by hand. */
  formKey: string | null;
  /** YYYY-MM of a monthly template task (the report's period). */
  periodKey: string | null;
  /** Closed by its milestone (project milestone task). */
  milestone: boolean;
  /** Mark done is offered (no form, not a milestone task, the user may change its status). */
  canMarkDone: boolean;
}

/** A month for the report period picker. */
export interface MonthOption {
  value: string;
  label: string;
  start: string;
  end: string;
}
