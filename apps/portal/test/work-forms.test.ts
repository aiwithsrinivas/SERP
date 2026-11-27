import { describe, expect, it } from 'vitest';
import { closesBySource, formatDayList, parseDayList, workRpc } from '@serp/db/work';
import en from '../../../packages/i18n/messages/en.json';
import te from '../../../packages/i18n/messages/te.json';
import {
  WORK_ERROR_KEYS, ruleFormSchema, safeTaskPath, statusFormSchema, taskFormSchema, templateFormSchema, todayIST, workErrorKey, workErrorParam,
} from '@/lib/work-forms';
import { boardGrouping, boardKey, bucketTone, statusTone, workload } from '@/lib/work-view';

const D = 'pilotdistrict';
const U = '00000000-0000-4000-8000-000000000001';
const plus = (n: number) => new Date(Date.parse(`${todayIST()}T00:00:00Z`) + n * 86_400_000).toISOString().slice(0, 10);

describe('task forms', () => {
  it('a new task needs a title, a due date not in the past and a place (the district unit by default)', () => {
    const ok = taskFormSchema.parse({ district: D, titleEn: ' Visit ', dueOn: plus(2), priority: 'normal', districtUnitId: U });
    expect(ok.titleEn).toBe('Visit');
    expect(ok.geoUnitId).toBe(U);
    const past = taskFormSchema.safeParse({ district: D, titleEn: 'X', dueOn: plus(-1), priority: 'normal', districtUnitId: U });
    expect(past.success).toBe(false);
    expect(past.error?.issues[0]?.message).toBe('tasks.validation.past');
    expect(taskFormSchema.safeParse({ district: D, titleEn: '', dueOn: plus(1), priority: 'normal', districtUnitId: U }).success).toBe(false);
  });
  it('blocked needs a reason and cancelled a note', () => {
    expect(statusFormSchema.safeParse({ district: D, id: U, status: 'blocked' }).success).toBe(false);
    expect(statusFormSchema.safeParse({ district: D, id: U, status: 'blocked', blockedReason: 'No meeting' }).success).toBe(true);
    expect(statusFormSchema.safeParse({ district: D, id: U, status: 'cancelled' }).success).toBe(false);
    expect(statusFormSchema.safeParse({ district: D, id: U, status: 'open' }).success).toBe(false);
  });
  it('a template needs a valid recurrence, owner permission and reminder days', () => {
    const base = { district: D, code: 'field.monthly_visit', titleEn: 'Visit', leadDays: '5', ownerKind: 'each_holder',
      ownerPermission: 'work.task.mine', priority: 'normal', districtUnitId: U };
    const monthly = templateFormSchema.parse({ ...base, freq: 'monthly', day: '5', reminderDays: '2, 1, 0' });
    expect(monthly.day).toBe(5);
    expect(monthly.weekday).toBeNull();
    expect(templateFormSchema.safeParse({ ...base, freq: 'monthly', day: '32' }).success).toBe(false);
    expect(templateFormSchema.safeParse({ ...base, freq: 'weekly', weekday: '5' }).success).toBe(true);
    expect(templateFormSchema.safeParse({ ...base, freq: 'once' }).success).toBe(false);
    expect(templateFormSchema.safeParse({ ...base, freq: 'monthly', day: '5', code: 'Bad Code' }).success).toBe(false);
    expect(templateFormSchema.safeParse({ ...base, freq: 'monthly', day: '5', reminderDays: '2, 2' }).success).toBe(false);
    expect(templateFormSchema.safeParse({ ...base, freq: 'monthly', day: '5', ownerPermission: 'APM' }).success).toBe(false);
  });
  it('a reminder-rule override sends null for an inherited field', () => {
    const r = ruleFormSchema.parse({ district: D, beforeMode: 'inherit', overdueDaily: 'inherit', holidayShift: 'no', channelsMode: 'set', channels: ['inapp', 'email'] });
    expect(r.beforeDays).toBeNull();
    expect(r.overdueDaily).toBeNull();
    expect(r.holidayShift).toBe('false');
    expect(r.channels).toBe('inapp,email');
    expect(ruleFormSchema.parse({ district: D, beforeMode: 'set', beforeDays: '1, 3' }).beforeDays).toBe('3,1');
    expect(ruleFormSchema.safeParse({ district: D, channelsMode: 'set', channels: [] }).success).toBe(false);
  });
  it('day lists', () => {
    expect(parseDayList('2, 1, 0')).toEqual([2, 1, 0]);
    expect(parseDayList('')).toEqual([]);
    expect(parseDayList('31')).toBeNull();
    expect(parseDayList('a')).toBeNull();
    expect(formatDayList([3, 1])).toBe('3, 1');
  });
  it('back paths stay inside the tasks section', () => {
    expect(safeTaskPath(D, `/d/${D}/tasks/abc`)).toBe(`/d/${D}/tasks/abc`);
    expect(safeTaskPath(D, 'https://example.invalid')).toBe(`/d/${D}/tasks`);
    expect(safeTaskPath(D, `/d/${D}/tasks/../staff`)).toBe(`/d/${D}/tasks`);
  });
});

describe('refusals', () => {
  it('map database refusals to messages, never the SQL text', () => {
    expect(workErrorKey('22023', 'tasks: this task is done by sending its form')).toBe('tasks.errors.form_task');
    expect(workErrorKey('22023', 'tasks: the task was already escalated today')).toBe('tasks.errors.already_today');
    expect(workErrorKey('42501', 'reminder rules: ladder is set by the Super Admin')).toBe('tasks.errors.locked');
    expect(workErrorKey('23514', 'tasks: the owner has no current role with tasks in this district')).toBe('tasks.errors.owner');
    expect(workErrorKey('40001')).toBe('tasks.errors.stale');
    expect(workErrorKey('XX000')).toBe('tasks.errors.unavailable');
    expect(workErrorParam('nope')).toBeNull();
  });
  it('every error key has an English and a Telugu message', () => {
    for (const k of [...WORK_ERROR_KEYS, 'check']) {
      expect(typeof (en.tasks.errors as Record<string, string>)[k], k).toBe('string');
      expect(typeof (te.tasks.errors as Record<string, string>)[k], k).toBe('string');
    }
  });
});

describe('board helpers', () => {
  const rows = [
    { owner_user_id: U, owner_permission: null, mandal_id: null, bucket: 'overdue' as const, status: 'open' as const },
    { owner_user_id: null, owner_permission: 'work.task.create', mandal_id: U, bucket: 'blocked' as const, status: 'blocked' as const },
    { owner_user_id: U, owner_permission: null, mandal_id: U, bucket: 'done' as const, status: 'done' as const },
  ];
  it('groups by owner, mandal or bucket', () => {
    expect(boardKey(rows[1]!, 'owner')).toBe('group:work.task.create');
    expect(boardKey(rows[0]!, 'mandal')).toBe('district');
    expect(boardKey(rows[0]!, 'bucket')).toBe('overdue');
    expect(boardGrouping('mandal')).toBe('mandal');
    expect(boardGrouping('x')).toBe('owner');
  });
  it('counts the workload of open tasks only', () => {
    expect(workload(rows)).toEqual({ open: 2, overdue: 1, blocked: 1 });
  });
  it('tones always come with text', () => {
    expect(statusTone('blocked')).toBe('bad');
    expect(bucketTone('today')).toBe('warn');
  });
  it('form and milestone tasks close by their source', () => {
    expect(closesBySource({ form_key: 'field.x_report', source_type: 'template' })).toBe(true);
    expect(closesBySource({ form_key: null, source_type: 'milestone' })).toBe(true);
    expect(closesBySource({ form_key: null, source_type: 'manual' })).toBe(false);
  });
  it('the job function is a service-only RPC; every other work RPC runs as the user', () => {
    expect(workRpc.work_run_due.service).toBe(true);
    expect(Object.entries(workRpc).filter(([k, v]) => k !== 'work_run_due' && v.service)).toEqual([]);
  });
});
