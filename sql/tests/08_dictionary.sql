-- The metric dictionary (metrics/dictionary.csv, loaded as the table metric_dictionary).
-- These checks keep the written definitions and the views in step with each other.

-- check: views_exist
-- table: metric_dictionary
-- kind: catalog
-- expect: 0
-- note: Every view named in the dictionary exists in the database.
SELECT view_name FROM metric_dictionary
WHERE view_name NOT IN (SELECT name FROM sqlite_master WHERE type = 'view')
UNION ALL
SELECT 'dictionary is empty' WHERE (SELECT COUNT(*) FROM metric_dictionary) = 0;

-- check: views_documented
-- table: metric_dictionary
-- kind: catalog
-- expect: 0
-- note: Every metric view in the database (names starting m_) is described in the dictionary, so no number is served without a definition.
SELECT name FROM sqlite_master
WHERE type = 'view' AND SUBSTR(name, 1, 2) = 'm_' AND name NOT IN (SELECT view_name FROM metric_dictionary);

-- check: required_fields_filled
-- table: metric_dictionary
-- kind: catalog
-- expect: 0
-- note: No dictionary field is blank: metric_id, metric_name, domain, definition, unit, grain, grain_columns, numerator, denominator, filters_exclusions, edge_cases, owner_role, view_name, source_project, derived_from, version, status, observation_cutoff.
SELECT metric_id, version FROM metric_dictionary WHERE metric_id IS NULL OR TRIM(metric_id) = '' OR metric_name IS NULL OR TRIM(metric_name) = '' OR domain IS NULL OR TRIM(domain) = '' OR definition IS NULL OR TRIM(definition) = '' OR unit IS NULL OR TRIM(unit) = '' OR grain IS NULL OR TRIM(grain) = '' OR grain_columns IS NULL OR TRIM(grain_columns) = '' OR numerator IS NULL OR TRIM(numerator) = '' OR denominator IS NULL OR TRIM(denominator) = '' OR filters_exclusions IS NULL OR TRIM(filters_exclusions) = '' OR edge_cases IS NULL OR TRIM(edge_cases) = '' OR owner_role IS NULL OR TRIM(owner_role) = '' OR view_name IS NULL OR TRIM(view_name) = '' OR source_project IS NULL OR TRIM(source_project) = '' OR derived_from IS NULL OR TRIM(derived_from) = '' OR version IS NULL OR TRIM(version) = '' OR status IS NULL OR TRIM(status) = '' OR observation_cutoff IS NULL OR TRIM(observation_cutoff) = '';

-- check: view_name_is_unique
-- table: metric_dictionary
-- kind: catalog
-- expect: 0
-- note: Each view is described once.
SELECT view_name, COUNT(*) FROM metric_dictionary GROUP BY view_name HAVING COUNT(*) > 1;

-- check: metric_and_version_are_unique
-- table: metric_dictionary
-- kind: catalog
-- expect: 0
-- note: Each metric id and version pair appears once.
SELECT metric_id, version, COUNT(*) FROM metric_dictionary GROUP BY metric_id, version HAVING COUNT(*) > 1;

-- check: owner_is_a_role
-- table: metric_dictionary
-- kind: catalog
-- expect: 0
-- note: The owner is one of the agreed roles, never a person: Retail operations manager, Retail finance lead, Customer service operations manager, Supply chain manager.
SELECT metric_id, owner_role FROM metric_dictionary WHERE owner_role NOT IN ('Retail operations manager', 'Retail finance lead', 'Customer service operations manager', 'Supply chain manager');

-- check: status_values
-- table: metric_dictionary
-- kind: catalog
-- expect: 0
-- note: Status is active, comparison-only or superseded.
SELECT metric_id, version, status FROM metric_dictionary WHERE status NOT IN ('active', 'comparison-only', 'superseded');

-- check: at_most_one_active_version
-- table: metric_dictionary
-- kind: catalog
-- expect: 0
-- note: A metric never has two active versions.
SELECT metric_id, COUNT(*) FROM metric_dictionary WHERE status = 'active' GROUP BY metric_id HAVING COUNT(*) > 1;

-- check: versions_are_consecutive
-- table: metric_dictionary
-- kind: catalog
-- expect: 0
-- note: The versions of a metric are 1, 2, 3 and so on, with no gaps.
SELECT metric_id FROM metric_dictionary
GROUP BY metric_id HAVING MIN(CAST(version AS INTEGER)) <> 1 OR MAX(CAST(version AS INTEGER)) <> COUNT(*);

-- check: source_project_is_known
-- table: metric_dictionary
-- kind: catalog
-- expect: 0
-- note: The source project is one of the three projects the definitions were taken from.
SELECT metric_id, source_project FROM metric_dictionary
WHERE source_project NOT IN ('retail-returns-analysis', 'service-operations', 'supplier-delivery');

-- check: view_has_value_columns
-- table: metric_dictionary
-- kind: catalog
-- expect: 0
-- note: Every metric view has the columns numerator, denominator and value.
SELECT d.view_name FROM metric_dictionary d
WHERE (SELECT COUNT(*) FROM pragma_table_info(d.view_name) p
       WHERE p.name IN ('numerator', 'denominator', 'value')) <> 3;

-- check: grain_columns_match_view
-- table: metric_dictionary
-- kind: catalog
-- expect: 0
-- note: The grain columns listed in the dictionary are exactly the columns that come before numerator in the view.
SELECT d.view_name, d.grain_columns FROM metric_dictionary d
WHERE (SELECT COUNT(*) FROM pragma_table_info(d.view_name) p
       WHERE p.cid < (SELECT n.cid FROM pragma_table_info(d.view_name) n WHERE n.name = 'numerator'))
      <> LENGTH(d.grain_columns) - LENGTH(REPLACE(d.grain_columns, ',', '')) + 1
   OR (SELECT COUNT(*) FROM pragma_table_info(d.view_name) p
       WHERE p.cid < (SELECT n.cid FROM pragma_table_info(d.view_name) n WHERE n.name = 'numerator')
         AND INSTR(',' || d.grain_columns || ',', ',' || p.name || ',') = 0) > 0;

-- check: cutoff_text_matches_parameters
-- table: metric_dictionary
-- kind: catalog
-- expect: 0
-- note: For the service and supplier metrics the observation cutoff written in the dictionary is the one stored in layer_params, so the text and the views cannot drift apart.
SELECT d.metric_id, d.version, d.observation_cutoff FROM metric_dictionary d
WHERE (d.domain = 'service' AND INSTR(d.observation_cutoff, (SELECT value FROM layer_params WHERE name = 'service_cutoff')) = 0)
   OR (d.domain = 'supplier' AND INSTR(d.observation_cutoff, (SELECT value FROM layer_params WHERE name = 'supplier_cutoff')) = 0);

-- check: metric_count_in_range
-- table: metric_dictionary
-- kind: catalog
-- expect: 0
-- note: The dictionary describes between 10 and 14 distinct metrics across the three domains.
SELECT COUNT(DISTINCT metric_id) AS metrics, COUNT(DISTINCT domain) AS domains FROM metric_dictionary
HAVING COUNT(DISTINCT metric_id) NOT BETWEEN 10 AND 14 OR COUNT(DISTINCT domain) <> 3;
