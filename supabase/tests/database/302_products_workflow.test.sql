-- SHG product catalogue slice 1 (DATABASE_DESIGN §10.3): the staff functions and the workflow. DPM creates and sends for
-- review (only with the producer type and the recorded consent), the PD approves or sends back, the District Admin
-- publishes and withdraws; the stamps come from the session; an approved product cannot be changed in place; prices are
-- optional and never pre-filled; the category comes from configuration; row version, slug and history rules.
begin;
select no_plan();
select tests.setup_cast();

create or replace function tests.pw_dcode(p_district uuid)
returns text language sql stable security definer set search_path = ''
as $$ select d.code from core.districts d where d.id = p_district $$;
create or replace function tests.pw_cat(p_n integer)
returns text language sql stable security definer set search_path = ''
as $$ select core.setting('public_site.product_categories', null) -> p_n ->> 'key' $$;
-- Security-invoker wrappers (run as the role under test).
create or replace function tests.pw_save(p_district uuid, p_id uuid, p_name text, p_slug text, p_type text, p_consent date,
                                         p_submit boolean, p_price numeric default null, p_unit text default null,
                                         p_row_version integer default null, p_category text default null)
returns uuid language sql volatile set search_path = ''
as $$
  select saved_id from portal.product_save(tests.pw_dcode(p_district), p_id, p_row_version, p_slug, coalesce(p_category, tests.pw_cat(0)),
    p_name, null, false, 'One line', null, p_unit, null, p_price, null, null, 'All year', null, p_type, null, p_consent,
    null, null, 10, p_submit)
$$;
create or replace function tests.pw_status(p_district uuid, p_id uuid)
returns text language sql stable set search_path = ''
as $$ select status from portal.products(tests.pw_dcode(p_district), p_id) $$;
create or replace function tests.pw_move(p_district uuid, p_id uuid, p_action text, p_note text default null)
returns text language sql volatile set search_path = ''
as $$ select portal.product_transition(tests.pw_dcode(p_district), p_id, p_action, p_note) $$;
grant execute on all functions in schema tests to authenticated, anon;

-- ===== categories and counts =========================================================================
select tests.authenticate_as('dpm_a');
select is((select count(*) from portal.product_categories(tests.pw_dcode(tests.id('A')))), 16::bigint, 'DPM A: 16 configured categories');
select is((select key from portal.product_categories(tests.pw_dcode(tests.id('A'))) where seq = 1), tests.pw_cat(0), 'categories in display order');
select is((select count(*) from portal.product_categories(tests.pw_dcode(tests.id('B')))), 0::bigint, 'DPM A: no categories of a district not in scope');

-- ===== create =======================================================================================
select tests.remember('P1', tests.pw_save(tests.id('A'), null, 'Mango Pickle (Avakaya)', null, null, null, false));
select is(tests.pw_status(tests.id('A'), tests.id('P1')), 'draft', 'a new product is a draft');
select is((select slug from portal.products(tests.pw_dcode(tests.id('A')), tests.id('P1'))), 'mango-pickle-avakaya', 'an empty slug is made from the English name');
select is((select price_inr from portal.products(tests.pw_dcode(tests.id('A')), tests.id('P1'))), null::numeric, 'no price unless one is entered (never pre-filled)');
select is((select min_order_en from portal.products(tests.pw_dcode(tests.id('A')), tests.id('P1'))), null, 'no minimum order unless one is entered');
select is((select producer_type from portal.products(tests.pw_dcode(tests.id('A')), tests.id('P1'))), null, 'no producer type unless one is entered');
select is((select trust_level::text from content.products where id = tests.id('P1')), 'reported', 'trust starts at reported');
select throws_ok($$select tests.pw_save(tests.id('A'), null, 'Another pickle', 'mango-pickle-avakaya', null, null, false)$$, '23505', null,
  'a duplicate slug in the district is refused');
select throws_ok($$select tests.pw_save(tests.id('A'), null, '', null, null, null, false)$$, '22023', null, 'the English name is required');
select throws_ok($$select tests.pw_save(tests.id('A'), null, 'Bad slug', 'Bad Slug!', null, null, false)$$, '22023', null, 'a slug is lower-case letters, digits and hyphens');
select throws_ok($$select tests.pw_save(tests.id('A'), null, 'No category', null, null, null, false, null, null, null, 'not_configured')$$, '22023', null,
  'a category that is not configured is refused');
select throws_ok($$select tests.pw_save(tests.id('A'), null, 'Priced', null, null, null, false, 120, null)$$, '22023', null, 'a price needs its unit');
select throws_ok($$select tests.pw_save(tests.id('A'), null, 'Free', null, null, null, false, 0, 'kg')$$, '22023', null, 'a price is more than zero');
select throws_ok($$select tests.pw_save(tests.id('A'), null, 'Wrong type', null, 'ms', null, false)$$, '22023', null, 'the producer type is SHG, FPO or VO');
select throws_ok($$select tests.pw_save(tests.id('A'), null, 'Future consent', null, 'shg', current_date + 400, false)$$, '22023', null,
  'the consent date cannot be in the future');
select throws_ok($$select tests.pw_save(tests.id('A'), null, 'Sent early', null, null, null, true)$$, '22023', null,
  'a product cannot be sent for review without the producer type and consent');
select throws_ok($$select tests.pw_save(tests.id('A'), null, 'Sent early 2', null, 'shg', null, true)$$, '22023', null,
  'nor with the producer type but no consent');
select throws_ok($$select tests.pw_move(tests.id('A'), tests.id('P1'), 'submit')$$, '22023', null,
  'submit is refused while the producer type and consent are missing');
select throws_ok($$insert into content.products (district_id, slug, category, name_en, status) values (tests.id('A'), 'direct-review', tests.pw_cat(0), 'X', 'in_review')$$,
  '23514', null, 'the table refuses an in-review product without producer type and consent (products_listing_ready)');
select throws_ok($$insert into content.products (district_id, slug, category, name_en) values (tests.id('A'), 'direct-bad-cat', 'not_configured', 'X')$$,
  '23514', null, 'the rule trigger refuses a category that is not configured');

-- Record the producer type and consent, with a price; then send for review.
select tests.remember('P1', tests.pw_save(tests.id('A'), tests.id('P1'), 'Mango Pickle (Avakaya)', 'mango-pickle-avakaya', 'shg', current_date - 1,
  false, 180, '500 g jar', 1));
select is((select price_inr from portal.products(tests.pw_dcode(tests.id('A')), tests.id('P1'))), 180.00::numeric, 'the price as entered');
select is((select (producer_consent_recorded_at at time zone 'Asia/Kolkata')::date from portal.products(tests.pw_dcode(tests.id('A')), tests.id('P1'))),
  current_date - 1, 'the consent date is stored as an IST date');
select throws_ok($$select tests.pw_save(tests.id('A'), tests.id('P1'), 'Stale', 'mango-pickle-avakaya', 'shg', current_date - 1, false, null, null, 1)$$,
  '40001', null, 'a stale row version is refused');
select is(tests.pw_move(tests.id('A'), tests.id('P1'), 'submit'), 'in_review', 'DPM A sends the product for review');
select throws_ok($$select tests.pw_move(tests.id('A'), tests.id('P1'), 'approve')$$, '42501', null, 'DPM A cannot approve');
select throws_ok($$select tests.pw_move(tests.id('A'), tests.id('P1'), 'publish')$$, '42501', null, 'DPM A cannot publish');
select tests.remember('P2', tests.pw_save(tests.id('A'), null, 'Ragi Flour', null, 'fpo', current_date, true));
select is(tests.pw_status(tests.id('A'), tests.id('P2')), 'in_review', 'a product with producer and consent can be sent for review on save');

-- ===== PD approves and sends back ======================================================================
select tests.authenticate_as('pd_a');
select throws_ok($$select tests.pw_save(tests.id('A'), null, 'PD product', null, null, null, false)$$, '42501', null, 'PD A cannot create products');
select is((select count(*) from portal.product_queue(tests.pw_dcode(tests.id('A'))) where status = 'in_review'), 2::bigint, 'PD A: two products wait for review');
select is((select created_by_name from portal.product_queue(tests.pw_dcode(tests.id('A'))) where id = tests.id('P1')), 'dpm_a', 'queue: who created it');
select is((select item_type from portal.product_queue(tests.pw_dcode(tests.id('A'))) where id = tests.id('P1')), 'product', 'queue rows are of item type product');
select is(tests.pw_move(tests.id('A'), tests.id('P1'), 'approve'), 'approved', 'PD A approves');
select is((select approved_by from content.products where id = tests.id('P1')), tests.uid('pd_a'), 'the approval stamp is the PD (from the session)');
select is((select trust_level::text from content.products where id = tests.id('P1')), 'approved', 'trust follows the status');
select throws_ok($$select tests.pw_move(tests.id('A'), tests.id('P1'), 'publish')$$, '42501', null, 'PD A cannot publish');
select throws_ok($$select tests.pw_move(tests.id('A'), tests.id('P2'), 'send_back')$$, '22023', null, 'sending back needs a note');
select is(tests.pw_move(tests.id('A'), tests.id('P2'), 'send_back', 'Please add the unit and the price list'), 'draft', 'PD A sends the other back');
select is((select note from portal.product_history(tests.pw_dcode(tests.id('A')), tests.id('P2')) where to_status = 'draft' limit 1),
  'Please add the unit and the price list', 'the send-back note is in the history');
select ok((select count(*) from portal.product_history(tests.pw_dcode(tests.id('A')), tests.id('P1'))) >= 3, 'history: created, sent, approved');
select is((select actor_name from portal.product_history(tests.pw_dcode(tests.id('A')), tests.id('P1')) where to_status = 'approved'), 'pd_a',
  'history names the approver');

-- An approved product cannot be changed in place.
select tests.authenticate_as('dpm_a');
select throws_ok($$update content.products set name_en = 'Changed after approval' where id = tests.id('P1')$$, '42501', null,
  'an approved product cannot be edited while it stays approved (guard v2)');
select tests.authenticate_as('da_a');
select throws_ok($$select tests.pw_move(tests.id('A'), tests.id('P2'), 'approve')$$, '42501', null, 'DA A cannot approve');

-- ===== DA publishes, edits live, withdraws ==============================================================
select is(tests.pw_move(tests.id('A'), tests.id('P1'), 'publish'), 'published', 'DA A publishes the approved product');
select is((select published_by from content.products where id = tests.id('P1')), tests.uid('da_a'), 'the publication stamp is the DA');
select is((select approved_by from content.products where id = tests.id('P1')), tests.uid('pd_a'), 'the approval stamp is kept');
select is((select trust_level::text from content.products where id = tests.id('P1')), 'published', 'trust published');
select lives_ok($$update content.products set approved_by = null, published_by = null where id = tests.id('P1')$$,
  'a client may send stamps, but the guard restores them');
select is((select approved_by from content.products where id = tests.id('P1')), tests.uid('pd_a'), 'the approval stamp is still the PD');
select tests.remember('P1', tests.pw_save(tests.id('A'), tests.id('P1'), 'Mango Pickle (Avakaya)', 'mango-pickle-avakaya', 'shg', current_date - 1,
  false, 190, '500 g jar'));
select is(tests.pw_status(tests.id('A'), tests.id('P1')), 'published', 'a published product edited by the DA stays published');
select throws_ok($$select tests.pw_save(tests.id('A'), tests.id('P1'), 'Mango Pickle (Avakaya)', 'mango-pickle-avakaya', null, null, false)$$, '22023', null,
  'a published product keeps its producer type and consent');
select throws_ok($$select tests.pw_move(tests.id('A'), tests.id('P1'), 'withdraw')$$, '22023', null, 'withdrawing needs a reason');
select is(tests.pw_move(tests.id('A'), tests.id('P1'), 'withdraw', 'Producer group asked to pause'), 'withdrawn', 'DA A withdraws');
select is((select note from portal.product_history(tests.pw_dcode(tests.id('A')), tests.id('P1')) where to_status = 'withdrawn'),
  'Producer group asked to pause', 'the withdrawal reason is in the history');
select throws_ok($$select tests.pw_move(tests.id('A'), tests.id('P1'), 'publish')$$, '22023', null, 'a withdrawn product cannot be published again directly');

-- ===== counts, another district, other roles ===============================================================
select is((select n from portal.product_counts(tests.pw_dcode(tests.id('A'))) where status = 'withdrawn'), 1::bigint, 'counts: one withdrawn');
select is((select n from portal.product_counts(tests.pw_dcode(tests.id('A'))) where status = 'draft'), 1::bigint, 'counts: one draft');
select tests.authenticate_as('da_b');
select is((select count(*) from portal.products(tests.pw_dcode(tests.id('A')), null)), 0::bigint, 'DA B: no product of A');
select throws_ok($$select tests.pw_move(tests.id('A'), tests.id('P2'), 'submit')$$, '42501', null, 'DA B: A is not in scope');
select throws_ok($$select tests.pw_save(tests.id('B'), tests.id('P2'), 'Moved', null, null, null, false)$$, 'P0002', null, 'DA B: a product of A is not found in B');
select tests.authenticate_as('apm_a');
select is((select count(*) from portal.products(tests.pw_dcode(tests.id('A')), null)), 0::bigint, 'APM A: district-level products are not in a mandal scope');
select tests.authenticate_as('partner_a');
select is((select count(*) from portal.product_queue(tests.pw_dcode(tests.id('A')))), 0::bigint, 'partner: empty queue');
select tests.clear_authentication();

select * from finish();
rollback;
