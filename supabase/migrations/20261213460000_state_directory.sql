-- Every state's own offices in the pathway directory (next steps plan §4),
-- behind content.state_directory (seeded OFF). Owner 2026-12-10: "We need
-- the other states don't wait".
--
-- 1. content.state_directory, seeded OFF.
-- 2. get_pathway_directory(topic, region): a learner picks their state on the
--    device (nothing is stored on the server) and the read returns the
--    nationwide sections and that state's. Off: the region is ignored and the
--    read is what it was (nationwide sections and Florida's).
-- 3. The directory is published again with seven sections for each of the
--    other 49 states and DC (aid, training, jobs, adult school, licences,
--    business, the arts), each office taken from a national list (ed.gov,
--    Apprenticeship.gov, CareerOneStop, NCSBN, NASS, FTA, NASAA) and every
--    link opened on 2026-12-10. Existing sections are unchanged.

-- 1. The switch ------------------------------------------------------------------------
INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('content.state_directory', 'Offices in every state (pathway directory)', 'Content', 'release', false, 'experimental', false,
  'A state picker on Paying for school, Training and the Put it to use pages; the directory then shows the nationwide sections and the picked state''s own offices (aid, apprenticeships, job bank, adult education, nursing board, business registration and taxes, arts agency). The state is kept on the device only. Off: no picker, and the directory shows the nationwide and Florida sections as before')
ON CONFLICT (feature_key) DO NOTHING;

-- 2. The read, by state ------------------------------------------------------------------
DROP FUNCTION public.get_pathway_directory(text);
CREATE FUNCTION public.get_pathway_directory(p_topic text DEFAULT NULL, p_region text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_put_to_use boolean;
  v_states boolean;
BEGIN
  IF NOT private.site_feature_enabled('content.pathway_directory') THEN
    RETURN '[]'::jsonb;
  END IF;
  IF p_topic IS NOT NULL
     AND p_topic NOT IN ('paying', 'training', 'licences', 'jobs', 'school', 'business', 'hobbies') THEN
    RAISE EXCEPTION 'unknown_topic' USING ERRCODE = '22023';
  END IF;
  v_states := private.site_feature_enabled('content.state_directory');
  IF v_states AND p_region IS NOT NULL AND (p_region !~ '^[A-Z]{2}$' OR p_region = 'US') THEN
    RAISE EXCEPTION 'unknown_region' USING ERRCODE = '22023';
  END IF;
  v_put_to_use := private.site_feature_enabled('learning.put_it_to_use');
  RETURN coalesce((
    SELECT jsonb_agg(jsonb_build_object(
             'id', d.id,
             'key', d.section_key,
             'revision', d.revision,
             'topic', d.topic,
             'region', d.region,
             'title', d.title,
             'summary', d.summary,
             'entries', d.entries,
             'sources', d.sources)
           ORDER BY d.position, d.section_key)
      FROM private.pathway_directory_versions d
     WHERE d.publication_status = 'published'
       AND (p_topic IS NULL OR d.topic = p_topic)
       AND (d.topic IN ('paying', 'training') OR v_put_to_use)
       AND (d.region = 'US'
            OR (NOT v_states AND d.region = 'FL')
            OR (v_states AND d.region = p_region))), '[]'::jsonb);
END;
$$;
REVOKE ALL ON FUNCTION public.get_pathway_directory(text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_pathway_directory(text, text) TO anon, authenticated;

-- 3. Content published again --------------------------------------------------------------
-- content/pathways/pathway_directory.json
SELECT public.publish_pathway_directory($manifest$
{
  "schema_version": 1,
  "about": "Pathway directory (next steps plan NS-6 and NS-7; Put it to use, NS-9): short, checked facts with official links. Learner-facing text: needs the owner's approval before the switch content.pathway_directory is turned on. Published by the migration that calls public.publish_pathway_directory with this exact JSON; validate with python tool/verify_content_freshness.py.",
  "check": {
    "checked_at": "2026-12-10",
    "checker_kind": "ai",
    "checker_label": "AI assistant",
    "method": "Each entry compared with the official page it links to: aid and training on 2026-12-08; jobs, tests, licences, business and hobbies on 2026-12-09; every state's FAFSA date (studentaid.gov) on 2026-12-10. Other states' offices on 2026-12-10, from the national lists named in each section (ed.gov, Apprenticeship.gov, CareerOneStop, NCSBN, NASS, FTA, NASAA); every link opened."
  },
  "sections": [
    {
      "key": "federal-aid",
      "revision": 2,
      "topic": "paying",
      "region": "US",
      "title": "Federal student aid",
      "summary": "Grants, work-study and loans from the U.S. Department of Education. One free form, the FAFSA, is how you apply for all of them.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa",
          "title": "The FAFSA",
          "text": "Fill in the Free Application for Federal Student Aid every year you are in school. It is free on the official .gov site. For school between 1 July 2027 and 30 June 2028, use the 2027–28 form. The federal deadline is 30 June 2028, but states and schools set earlier ones, and some aid runs out, so apply early.",
          "link": {
            "title": "StudentAid.gov: Filling Out the FAFSA Form",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"
          },
          "dates": [
            {
              "title": "Federal FAFSA deadline for 2027–28",
              "date": "2028-06-30"
            }
          ]
        },
        {
          "id": "pell-grant",
          "title": "Pell Grant",
          "text": "Money for undergraduates with exceptional financial need that usually does not have to be paid back. The most for 2026–27 is $7,395; your amount depends on your FAFSA, your school's cost and whether you study full-time. Some short job-training programs can qualify too: ask the school.",
          "link": {
            "title": "StudentAid.gov: Federal Pell Grants",
            "url": "https://studentaid.gov/understand-aid/types/grants/pell"
          }
        },
        {
          "id": "fseog",
          "title": "Supplemental grant (FSEOG)",
          "text": "Some schools also give $100 to $4,000 a year to undergraduates with the most need. Not every school takes part, and each school's money runs out, so apply early.",
          "link": {
            "title": "StudentAid.gov: FSEOG",
            "url": "https://studentaid.gov/understand-aid/types/grants/fseog"
          }
        },
        {
          "id": "work-study",
          "title": "Work-study",
          "text": "Part-time jobs on or off campus for students with financial need, paying at least the federal minimum wage. Ask your school's financial aid office whether it takes part.",
          "link": {
            "title": "StudentAid.gov: Work-Study Jobs",
            "url": "https://studentaid.gov/understand-aid/types/work-study"
          }
        },
        {
          "id": "direct-loans",
          "title": "Federal student loans",
          "text": "Loans have to be paid back. Subsidized loans are for undergraduates with financial need, and the government pays the interest while you are in school at least half-time. Unsubsidized loans do not need financial need, and interest adds up from the start. Your school decides how much you can borrow, within federal limits.",
          "link": {
            "title": "StudentAid.gov: Subsidized and Unsubsidized Loans",
            "url": "https://studentaid.gov/understand-aid/types/loans/subsidized-unsubsidized"
          }
        },
        {
          "id": "plus-loans",
          "title": "PLUS loans",
          "text": "Parents of dependent undergraduates can borrow a Parent PLUS loan after a credit check. Since 1 July 2026, graduate students borrowing for a new program can no longer get a Grad PLUS loan, and new borrowing limits apply.",
          "link": {
            "title": "StudentAid.gov: PLUS Loans",
            "url": "https://studentaid.gov/understand-aid/types/loans/plus"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: Filling Out the FAFSA Form",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"
        },
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "StudentAid.gov: Federal Pell Grants",
          "url": "https://studentaid.gov/understand-aid/types/grants/pell"
        },
        {
          "title": "StudentAid.gov: FSEOG",
          "url": "https://studentaid.gov/understand-aid/types/grants/fseog"
        },
        {
          "title": "StudentAid.gov: Work-Study Jobs",
          "url": "https://studentaid.gov/understand-aid/types/work-study"
        },
        {
          "title": "StudentAid.gov: Subsidized and Unsubsidized Loans",
          "url": "https://studentaid.gov/understand-aid/types/loans/subsidized-unsubsidized"
        },
        {
          "title": "StudentAid.gov: PLUS Loans",
          "url": "https://studentaid.gov/understand-aid/types/loans/plus"
        }
      ]
    },
    {
      "key": "florida-aid",
      "revision": 2,
      "topic": "paying",
      "region": "FL",
      "title": "Florida aid",
      "summary": "Florida's own scholarships and grants, run by the Office of Student Financial Assistance.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "florida-fafsa-deadline",
          "title": "Florida's FAFSA deadline",
          "text": "For 2027–28 aid, Florida's FAFSA deadline is 15 May 2027 (the date your form is processed). Your school may set an earlier one.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Florida FAFSA deadline for 2027–28 aid",
              "date": "2027-05-15"
            }
          ]
        },
        {
          "id": "ffaa",
          "title": "Florida Financial Aid Application (FFAA)",
          "text": "Florida's scholarships use their own form, the FFAA, separate from the FAFSA. High school seniors can file it from 1 October of their senior year.",
          "link": {
            "title": "Florida OSFA: Florida Student Scholarship and Grant Programs",
            "url": "https://www.floridastudentfinancialaidsg.org/SAPHome/SAPHome"
          }
        },
        {
          "id": "bright-futures",
          "title": "Bright Futures",
          "text": "Lottery-funded scholarships for Florida high school graduates, based on grades, test scores and 100 hours of volunteer service or paid work. 2027 graduates must file the FFAA between 1 October 2026 and 31 August 2027, or they cannot get the scholarship.",
          "link": {
            "title": "Florida OSFA: Bright Futures Scholarship Program",
            "url": "https://www.floridastudentfinancialaidsg.org/SAPBFMAIN/SAPBFMAIN"
          },
          "dates": [
            {
              "title": "Bright Futures: last day for 2027 graduates to file the FFAA",
              "date": "2027-08-31"
            }
          ]
        },
        {
          "id": "fsag",
          "title": "Florida Student Assistance Grant (FSAG)",
          "text": "A grant for Florida residents in an undergraduate degree program who have substantial financial need. You apply through the FAFSA; each school sets its own deadline and amount, so ask its financial aid office.",
          "link": {
            "title": "Florida OSFA: FSAG fact sheet",
            "url": "https://www.floridastudentfinancialaidsg.org/PDF/factsheets/FSAG.pdf"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Florida OSFA: Florida Student Scholarship and Grant Programs",
          "url": "https://www.floridastudentfinancialaidsg.org/SAPHome/SAPHome"
        },
        {
          "title": "Florida OSFA: 2027-28 FFAA Reference Guide",
          "url": "https://www.floridastudentfinancialaidsg.org/PDF/FFAA%20Guide.pdf"
        },
        {
          "title": "Florida OSFA: Bright Futures Student Handbook, Chapter 1 (2026-27)",
          "url": "https://www.floridastudentfinancialaidsg.org/PDF/BFHandbookChapter1.pdf"
        },
        {
          "title": "Florida OSFA: Bright Futures Scholarship Program",
          "url": "https://www.floridastudentfinancialaidsg.org/SAPBFMAIN/SAPBFMAIN"
        },
        {
          "title": "Florida OSFA: FSAG fact sheet (2026-27)",
          "url": "https://www.floridastudentfinancialaidsg.org/PDF/factsheets/FSAG.pdf"
        }
      ]
    },
    {
      "key": "alabama-aid",
      "revision": 1,
      "topic": "paying",
      "region": "AL",
      "title": "Alabama aid",
      "summary": "Alabama's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Alabama's FAFSA date",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Alabama Commission on Higher Education is Alabama's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Alabama Commission on Higher Education",
            "url": "https://ache.edu/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Alabama Commission on Higher Education",
          "url": "https://ache.edu/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Alabama",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/al"
        }
      ]
    },
    {
      "key": "alaska-aid",
      "revision": 1,
      "topic": "paying",
      "region": "AK",
      "title": "Alaska aid",
      "summary": "Alaska's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Alaska's FAFSA date",
          "text": "Alaska Education Grant: file as soon as you can after 1 October 2026; money is given until it runs out. Alaska Performance Scholarship: file by 30 June 2027 for priority.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Alaska Performance Scholarship: FAFSA priority date",
              "date": "2027-06-30"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Alaska Commission on Postsecondary Education is Alaska's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Alaska Commission on Postsecondary Education",
            "url": "https://acpe.alaska.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Alaska Commission on Postsecondary Education",
          "url": "https://acpe.alaska.gov/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Alaska",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ak"
        }
      ]
    },
    {
      "key": "arizona-aid",
      "revision": 1,
      "topic": "paying",
      "region": "AZ",
      "title": "Arizona aid",
      "summary": "Arizona's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Arizona's FAFSA date",
          "text": "Arizona Promise Program: file by 1 April 2027 for priority.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Arizona Promise Program: FAFSA priority date",
              "date": "2027-04-01"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Arizona Board of Regents is Arizona's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Arizona Board of Regents",
            "url": "https://azregents.edu/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Arizona Board of Regents",
          "url": "https://azregents.edu/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Arizona",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/az"
        }
      ]
    },
    {
      "key": "arkansas-aid",
      "revision": 1,
      "topic": "paying",
      "region": "AR",
      "title": "Arkansas aid",
      "summary": "Arkansas's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Arkansas's FAFSA date",
          "text": "Governor's Scholars (Distinguished): file by 1 March 2027. Academic Challenge and Governor's Scholars (Non-Distinguished): by 1 July 2027. Arkansas Future Grant: by 1 July 2027 for the fall term, by 10 January 2028 for spring.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Arkansas Governor's Scholars (Distinguished): FAFSA deadline",
              "date": "2027-03-01"
            },
            {
              "title": "Arkansas Academic Challenge and Future Grant (fall): FAFSA deadline",
              "date": "2027-07-01"
            },
            {
              "title": "Arkansas Future Grant (spring): FAFSA deadline",
              "date": "2028-01-10"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Arkansas Department of Higher Education is Arkansas's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Arkansas Department of Higher Education",
            "url": "https://adhe.edu/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Arkansas Department of Higher Education",
          "url": "https://adhe.edu/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Arkansas",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ar"
        }
      ]
    },
    {
      "key": "california-aid",
      "revision": 1,
      "topic": "paying",
      "region": "CA",
      "title": "California aid",
      "summary": "California's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "California's FAFSA date",
          "text": "Most state aid, including Cal Grant: file by 2 March 2027 (postmark date); for Cal Grant your school also sends your GPA by then. More community college Cal Grants: by 2 September 2027. If you can't use the FAFSA, California has its own form, the California Dream Act Application.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "California state aid and Cal Grant: FAFSA deadline",
              "date": "2027-03-02"
            },
            {
              "title": "California community college Cal Grant: FAFSA deadline",
              "date": "2027-09-02"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "California Student Aid Commission is California's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "California Student Aid Commission",
            "url": "https://www.csac.ca.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "California Student Aid Commission",
          "url": "https://www.csac.ca.gov/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for California",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ca"
        }
      ]
    },
    {
      "key": "colorado-aid",
      "revision": 1,
      "topic": "paying",
      "region": "CO",
      "title": "Colorado aid",
      "summary": "Colorado's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Colorado's FAFSA date",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Colorado Department of Higher Education is the state office to ask about Colorado's own grants and scholarships and how to apply.",
          "link": {
            "title": "Colorado Department of Higher Education",
            "url": "https://cdhe.colorado.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Colorado Department of Higher Education",
          "url": "https://cdhe.colorado.gov/"
        }
      ]
    },
    {
      "key": "connecticut-aid",
      "revision": 1,
      "topic": "paying",
      "region": "CT",
      "title": "Connecticut aid",
      "summary": "Connecticut's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Connecticut's FAFSA date",
          "text": "File by 15 February 2027 (midnight Central time) for priority. Your school may ask for more forms.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Connecticut: FAFSA priority date",
              "date": "2027-02-15"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Office of Higher Education is Connecticut's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Office of Higher Education",
            "url": "https://portal.ct.gov/ohe"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Office of Higher Education",
          "url": "https://portal.ct.gov/ohe"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Connecticut",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ct"
        }
      ]
    },
    {
      "key": "delaware-aid",
      "revision": 1,
      "topic": "paying",
      "region": "DE",
      "title": "Delaware aid",
      "summary": "Delaware's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Delaware's FAFSA date",
          "text": "File by 15 May 2027 (midnight Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Delaware: FAFSA deadline",
              "date": "2027-05-15"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Delaware Higher Education Commission is Delaware's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Delaware Higher Education Commission",
            "url": "https://delaware.gov/guides/higher-education/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Delaware Higher Education Commission",
          "url": "https://delaware.gov/guides/higher-education/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Delaware",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/de"
        }
      ]
    },
    {
      "key": "district-of-columbia-aid",
      "revision": 1,
      "topic": "paying",
      "region": "DC",
      "title": "The District of Columbia aid",
      "summary": "The District of Columbia's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "The District of Columbia's FAFSA date",
          "text": "File by 25 June 2027 for priority. DC Tuition Assistance Grant: finish the DC OneApp and send its papers by 1 July 2027.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "District of Columbia: FAFSA priority date",
              "date": "2027-06-25"
            },
            {
              "title": "DC Tuition Assistance Grant: DC OneApp priority date",
              "date": "2027-07-01"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "The DC Tuition Assistance Grant (DCTAG), run by the Office of the State Superintendent of Education, helps District residents pay for college. Its page says who can apply and when.",
          "link": {
            "title": "DC Tuition Assistance Grant (OSSE)",
            "url": "https://osse.dc.gov/dctag"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "DC Tuition Assistance Grant (OSSE)",
          "url": "https://osse.dc.gov/dctag"
        }
      ]
    },
    {
      "key": "georgia-aid",
      "revision": 1,
      "topic": "paying",
      "region": "GA",
      "title": "Georgia aid",
      "summary": "Georgia's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Georgia's FAFSA date",
          "text": "File as soon as you can after 1 October 2026. GAfutures.org has Georgia's programs; you may need more forms.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Georgia Student Finance Commission (GAfutures) is the state office to ask about Georgia's own grants and scholarships and how to apply.",
          "link": {
            "title": "Georgia Student Finance Commission (GAfutures)",
            "url": "https://www.gafutures.org/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Georgia Student Finance Commission (GAfutures)",
          "url": "https://www.gafutures.org/"
        }
      ]
    },
    {
      "key": "hawaii-aid",
      "revision": 1,
      "topic": "paying",
      "region": "HI",
      "title": "Hawaii aid",
      "summary": "Hawaii's FAFSA date.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Hawaii's FAFSA date",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        }
      ]
    },
    {
      "key": "idaho-aid",
      "revision": 1,
      "topic": "paying",
      "region": "ID",
      "title": "Idaho aid",
      "summary": "Idaho's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Idaho's FAFSA date",
          "text": "Opportunity Scholarship: file by 1 March 2027 (midnight Mountain time). You may need more forms.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Idaho Opportunity Scholarship: FAFSA deadline",
              "date": "2027-03-01"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Idaho State Board of Education is the state office to ask about Idaho's own grants and scholarships and how to apply.",
          "link": {
            "title": "Idaho State Board of Education",
            "url": "https://boardofed.idaho.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Idaho State Board of Education",
          "url": "https://boardofed.idaho.gov/"
        }
      ]
    },
    {
      "key": "illinois-aid",
      "revision": 1,
      "topic": "paying",
      "region": "IL",
      "title": "Illinois aid",
      "summary": "Illinois's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Illinois's FAFSA date",
          "text": "Monetary Award Program: file as soon as you can after 1 October 2026; money is given until it runs out. isac.org has more.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Illinois Student Assistance Commission is the state office to ask about Illinois's own grants and scholarships and how to apply.",
          "link": {
            "title": "Illinois Student Assistance Commission",
            "url": "https://www.isac.org/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Illinois Student Assistance Commission",
          "url": "https://www.isac.org/"
        }
      ]
    },
    {
      "key": "indiana-aid",
      "revision": 1,
      "topic": "paying",
      "region": "IN",
      "title": "Indiana aid",
      "summary": "Indiana's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Indiana's FAFSA date",
          "text": "File by 15 April 2027 for the Adult Student Grant, Workforce Ready Grant, Frank O'Bannon Grant and 21st Century Scholarship.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Indiana state aid: FAFSA deadline",
              "date": "2027-04-15"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Indiana Commission for Higher Education is Indiana's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Indiana Commission for Higher Education",
            "url": "https://www.in.gov/che/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Indiana Commission for Higher Education",
          "url": "https://www.in.gov/che/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Indiana",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/in"
        }
      ]
    },
    {
      "key": "iowa-aid",
      "revision": 1,
      "topic": "paying",
      "region": "IA",
      "title": "Iowa aid",
      "summary": "Iowa's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Iowa's FAFSA date",
          "text": "File by 1 July 2027 (midnight Central time). Some programs have earlier dates: ask your school.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Iowa: FAFSA deadline",
              "date": "2027-07-01"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Iowa College Student Aid Commission is Iowa's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Iowa College Student Aid Commission",
            "url": "https://educate.iowa.gov/higher-ed"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Iowa College Student Aid Commission",
          "url": "https://educate.iowa.gov/higher-ed"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Iowa",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ia"
        }
      ]
    },
    {
      "key": "kansas-aid",
      "revision": 1,
      "topic": "paying",
      "region": "KS",
      "title": "Kansas aid",
      "summary": "Kansas's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Kansas's FAFSA date",
          "text": "File by 1 April 2027 (midnight Central time) for priority.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Kansas: FAFSA priority date",
              "date": "2027-04-01"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Kansas Board of Regents is Kansas's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Kansas Board of Regents",
            "url": "https://kansasregents.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Kansas Board of Regents",
          "url": "https://kansasregents.gov/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Kansas",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ks"
        }
      ]
    },
    {
      "key": "kentucky-aid",
      "revision": 1,
      "topic": "paying",
      "region": "KY",
      "title": "Kentucky aid",
      "summary": "Kentucky's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Kentucky's FAFSA date",
          "text": "File as soon as you can after 1 October 2026; money is given until it runs out.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Kentucky Higher Education Assistance Authority is Kentucky's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Kentucky Higher Education Assistance Authority",
            "url": "https://www.kheaa.com/web/home.faces"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Kentucky Higher Education Assistance Authority",
          "url": "https://www.kheaa.com/web/home.faces"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Kentucky",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ky"
        }
      ]
    },
    {
      "key": "louisiana-aid",
      "revision": 1,
      "topic": "paying",
      "region": "LA",
      "title": "Louisiana aid",
      "summary": "Louisiana's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Louisiana's FAFSA date",
          "text": "File by 30 June 2028. The state suggests filing by 1 February 2027.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Louisiana: suggested FAFSA date",
              "date": "2027-02-01"
            },
            {
              "title": "Louisiana: FAFSA deadline",
              "date": "2028-06-30"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Louisiana Office of Student Financial Assistance is the state office to ask about Louisiana's own grants and scholarships and how to apply.",
          "link": {
            "title": "Louisiana Office of Student Financial Assistance",
            "url": "https://www.osfa.la.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Louisiana Office of Student Financial Assistance",
          "url": "https://www.osfa.la.gov/"
        }
      ]
    },
    {
      "key": "maine-aid",
      "revision": 1,
      "topic": "paying",
      "region": "ME",
      "title": "Maine aid",
      "summary": "Maine's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Maine's FAFSA date",
          "text": "File by 1 May 2027 (the date it is received).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Maine: FAFSA deadline",
              "date": "2027-05-01"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Finance Authority of Maine is Maine's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Finance Authority of Maine",
            "url": "https://www.famemaine.com/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Finance Authority of Maine",
          "url": "https://www.famemaine.com/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Maine",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/me"
        }
      ]
    },
    {
      "key": "maryland-aid",
      "revision": 1,
      "topic": "paying",
      "region": "MD",
      "title": "Maryland aid",
      "summary": "Maryland's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Maryland's FAFSA date",
          "text": "Howard P. Rawlings Educational Excellence Awards: file by 1 March 2027 (the date it is received).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Maryland Educational Excellence Awards: FAFSA deadline",
              "date": "2027-03-01"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Maryland Higher Education Commission is Maryland's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Maryland Higher Education Commission",
            "url": "https://mhec.maryland.gov/Pages/default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Maryland Higher Education Commission",
          "url": "https://mhec.maryland.gov/Pages/default.aspx"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Maryland",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/md"
        }
      ]
    },
    {
      "key": "massachusetts-aid",
      "revision": 1,
      "topic": "paying",
      "region": "MA",
      "title": "Massachusetts aid",
      "summary": "Massachusetts's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Massachusetts's FAFSA date",
          "text": "File by 1 May 2027 (midnight Central time) for priority.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Massachusetts: FAFSA priority date",
              "date": "2027-05-01"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Massachusetts Department of Higher Education is Massachusetts's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Massachusetts Department of Higher Education",
            "url": "https://www.mass.edu/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Massachusetts Department of Higher Education",
          "url": "https://www.mass.edu/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Massachusetts",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ma"
        }
      ]
    },
    {
      "key": "michigan-aid",
      "revision": 1,
      "topic": "paying",
      "region": "MI",
      "title": "Michigan aid",
      "summary": "Michigan's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Michigan's FAFSA date",
          "text": "Michigan Competitive Scholarship and Michigan Tuition Grant: file by 1 July 2027 (midnight Central time) for priority.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Michigan scholarships and grants: FAFSA priority date",
              "date": "2027-07-01"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Michigan Student Aid is Michigan's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Michigan Student Aid",
            "url": "https://www.michigan.gov/mistudentaid"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Michigan Student Aid",
          "url": "https://www.michigan.gov/mistudentaid"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Michigan",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/mi"
        }
      ]
    },
    {
      "key": "minnesota-aid",
      "revision": 1,
      "topic": "paying",
      "region": "MN",
      "title": "Minnesota aid",
      "summary": "Minnesota's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Minnesota's FAFSA date",
          "text": "State Grant: file by the 30th day of your term. North Star Promise: file by 1 February 2027 for priority. Other aid: ask your school.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Minnesota North Star Promise: FAFSA priority date",
              "date": "2027-02-01"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Minnesota Office of Higher Education is Minnesota's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Minnesota Office of Higher Education",
            "url": "https://ohe.mn.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Minnesota Office of Higher Education",
          "url": "https://ohe.mn.gov/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Minnesota",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/mn"
        }
      ]
    },
    {
      "key": "mississippi-aid",
      "revision": 1,
      "topic": "paying",
      "region": "MS",
      "title": "Mississippi aid",
      "summary": "Mississippi's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Mississippi's FAFSA date",
          "text": "HELP Grant: file by 30 April 2027. MTAG and MESG grants: file by 15 October 2027 (both midnight Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Mississippi HELP Grant: FAFSA deadline",
              "date": "2027-04-30"
            },
            {
              "title": "Mississippi MTAG and MESG: FAFSA deadline",
              "date": "2027-10-15"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Mississippi Office of Student Financial Aid is the state office to ask about Mississippi's own grants and scholarships and how to apply.",
          "link": {
            "title": "Mississippi Office of Student Financial Aid",
            "url": "https://www.msfinancialaid.org/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Mississippi Office of Student Financial Aid",
          "url": "https://www.msfinancialaid.org/"
        }
      ]
    },
    {
      "key": "missouri-aid",
      "revision": 1,
      "topic": "paying",
      "region": "MO",
      "title": "Missouri aid",
      "summary": "Missouri's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Missouri's FAFSA date",
          "text": "File by 1 February 2027 for priority. Forms are taken until 1 April 2027 (midnight Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Missouri: FAFSA priority date",
              "date": "2027-02-01"
            },
            {
              "title": "Missouri: last day for the FAFSA",
              "date": "2027-04-01"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Missouri Department of Higher Education and Workforce Development is Missouri's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Missouri Department of Higher Education and Workforce Development",
            "url": "https://dhewd.mo.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Missouri Department of Higher Education and Workforce Development",
          "url": "https://dhewd.mo.gov/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Missouri",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/mo"
        }
      ]
    },
    {
      "key": "montana-aid",
      "revision": 1,
      "topic": "paying",
      "region": "MT",
      "title": "Montana aid",
      "summary": "Montana's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Montana's FAFSA date",
          "text": "File as soon as you can after 1 October 2026 for priority. You may need more forms: ask your school.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Montana University System — Office of the Commissioner of Higher Education is Montana's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Montana University System — Office of the Commissioner of Higher Education",
            "url": "https://www.mus.edu/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Montana University System — Office of the Commissioner of Higher Education",
          "url": "https://www.mus.edu/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Montana",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/mt"
        }
      ]
    },
    {
      "key": "nebraska-aid",
      "revision": 1,
      "topic": "paying",
      "region": "NE",
      "title": "Nebraska aid",
      "summary": "Nebraska's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Nebraska's FAFSA date",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Coordinating Commission for Postsecondary Education is Nebraska's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Coordinating Commission for Postsecondary Education",
            "url": "https://ccpe.nebraska.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Coordinating Commission for Postsecondary Education",
          "url": "https://ccpe.nebraska.gov/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Nebraska",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ne"
        }
      ]
    },
    {
      "key": "nevada-aid",
      "revision": 1,
      "topic": "paying",
      "region": "NV",
      "title": "Nevada aid",
      "summary": "Nevada's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Nevada's FAFSA date",
          "text": "Silver State Opportunity Grant: file as soon as you can after 1 October 2026; money is given until it runs out. Nevada Promise Scholarship: by 1 April 2027. Other aid: ask your school.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Nevada Promise Scholarship: FAFSA deadline",
              "date": "2027-04-01"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Nevada System of Higher Education is the state office to ask about Nevada's own grants and scholarships and how to apply.",
          "link": {
            "title": "Nevada System of Higher Education",
            "url": "https://nshe.nevada.edu/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Nevada System of Higher Education",
          "url": "https://nshe.nevada.edu/"
        }
      ]
    },
    {
      "key": "new-hampshire-aid",
      "revision": 1,
      "topic": "paying",
      "region": "NH",
      "title": "New Hampshire aid",
      "summary": "New Hampshire's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "New Hampshire's FAFSA date",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Higher Education Commission is New Hampshire's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Higher Education Commission",
            "url": "https://www.education.nh.gov/who-we-are/higher-education-commission"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Higher Education Commission",
          "url": "https://www.education.nh.gov/who-we-are/higher-education-commission"
        },
        {
          "title": "U.S. Department of Education: State Contacts for New Hampshire",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/nh"
        }
      ]
    },
    {
      "key": "new-jersey-aid",
      "revision": 1,
      "topic": "paying",
      "region": "NJ",
      "title": "New Jersey aid",
      "summary": "New Jersey's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "New Jersey's FAFSA date",
          "text": "Tuition Aid Grant: if you had it in 2026–27, file by 15 April 2027. Everyone else: by 15 September 2027 for fall and spring, or by 15 February 2028 for spring only (11 p.m. Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "New Jersey Tuition Aid Grant (renewing): FAFSA deadline",
              "date": "2027-04-15"
            },
            {
              "title": "New Jersey Tuition Aid Grant (fall and spring): FAFSA deadline",
              "date": "2027-09-15"
            },
            {
              "title": "New Jersey Tuition Aid Grant (spring only): FAFSA deadline",
              "date": "2028-02-15"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Higher Education Student Assistance Authority is New Jersey's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Higher Education Student Assistance Authority",
            "url": "https://www.hesaa.org/Pages/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Higher Education Student Assistance Authority",
          "url": "https://www.hesaa.org/Pages/Default.aspx"
        },
        {
          "title": "U.S. Department of Education: State Contacts for New Jersey",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/nj"
        }
      ]
    },
    {
      "key": "new-mexico-aid",
      "revision": 1,
      "topic": "paying",
      "region": "NM",
      "title": "New Mexico aid",
      "summary": "New Mexico's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "New Mexico's FAFSA date",
          "text": "No state FAFSA deadline is listed for 2027–28; priority dates vary by school. Ask the financial aid office at your school; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "New Mexico Higher Education Department is New Mexico's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "New Mexico Higher Education Department",
            "url": "https://hed.nm.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "New Mexico Higher Education Department",
          "url": "https://hed.nm.gov/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for New Mexico",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/nm"
        }
      ]
    },
    {
      "key": "new-york-aid",
      "revision": 1,
      "topic": "paying",
      "region": "NY",
      "title": "New York aid",
      "summary": "New York's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "New York's FAFSA date",
          "text": "File by 30 June 2028 (midnight Central time). You may need more forms.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "New York: FAFSA deadline",
              "date": "2028-06-30"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "New York State Higher Education Services Corporation is New York's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "New York State Higher Education Services Corporation",
            "url": "https://hesc.ny.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "New York State Higher Education Services Corporation",
          "url": "https://hesc.ny.gov/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for New York",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ny"
        }
      ]
    },
    {
      "key": "north-carolina-aid",
      "revision": 1,
      "topic": "paying",
      "region": "NC",
      "title": "North Carolina aid",
      "summary": "North Carolina's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "North Carolina's FAFSA date",
          "text": "Priority dates depend on your school: private schools, as soon as you can after 1 October 2026; UNC System schools and community colleges, by 1 June 2027. Money is given until it runs out. CFNC.org has more.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "North Carolina UNC System and community colleges: FAFSA priority date",
              "date": "2027-06-01"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "College Foundation of North Carolina is North Carolina's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "College Foundation of North Carolina",
            "url": "https://www.cfnc.org/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "College Foundation of North Carolina",
          "url": "https://www.cfnc.org/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for North Carolina",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/nc"
        }
      ]
    },
    {
      "key": "north-dakota-aid",
      "revision": 1,
      "topic": "paying",
      "region": "ND",
      "title": "North Dakota aid",
      "summary": "North Dakota's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "North Dakota's FAFSA date",
          "text": "File as soon as you can after 1 October 2026; money is given until it runs out.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "North Dakota University System is the state office to ask about North Dakota's own grants and scholarships and how to apply.",
          "link": {
            "title": "North Dakota University System",
            "url": "https://ndus.edu/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "North Dakota University System",
          "url": "https://ndus.edu/"
        }
      ]
    },
    {
      "key": "ohio-aid",
      "revision": 1,
      "topic": "paying",
      "region": "OH",
      "title": "Ohio aid",
      "summary": "Ohio's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Ohio's FAFSA date",
          "text": "File by 1 October 2027 (midnight Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Ohio: FAFSA deadline",
              "date": "2027-10-01"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Ohio Department of Higher Education is Ohio's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Ohio Department of Higher Education",
            "url": "https://highered.ohio.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Ohio Department of Higher Education",
          "url": "https://highered.ohio.gov/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Ohio",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/oh"
        }
      ]
    },
    {
      "key": "oklahoma-aid",
      "revision": 1,
      "topic": "paying",
      "region": "OK",
      "title": "Oklahoma aid",
      "summary": "Oklahoma's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Oklahoma's FAFSA date",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Oklahoma State Regents for Higher Education is Oklahoma's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Oklahoma State Regents for Higher Education",
            "url": "https://okhighered.org/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Oklahoma State Regents for Higher Education",
          "url": "https://okhighered.org/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Oklahoma",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ok"
        }
      ]
    },
    {
      "key": "oregon-aid",
      "revision": 1,
      "topic": "paying",
      "region": "OR",
      "title": "Oregon aid",
      "summary": "Oregon's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Oregon's FAFSA date",
          "text": "Oregon Opportunity Grant: file the FAFSA or the Oregon Student Aid Application as soon as you can after 1 October 2026; money is given until it runs out. OSAC private scholarships: by 1 March 2027. Oregon Promise and other state grants: ask Oregon's Office of Student Access and Completion.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Oregon OSAC scholarships: FAFSA deadline",
              "date": "2027-03-01"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Oregon Higher Education Coordinating Commission is Oregon's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Oregon Higher Education Coordinating Commission",
            "url": "https://www.oregonstudentaid.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Oregon Higher Education Coordinating Commission",
          "url": "https://www.oregonstudentaid.gov/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Oregon",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/or"
        }
      ]
    },
    {
      "key": "pennsylvania-aid",
      "revision": 1,
      "topic": "paying",
      "region": "PA",
      "title": "Pennsylvania aid",
      "summary": "Pennsylvania's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Pennsylvania's FAFSA date",
          "text": "Most students: file by 1 May 2027. First-time applicants at a community college, business, trade or technical school, hospital school of nursing, open-admission college or two-year program that doesn't transfer: by 1 August 2027.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Pennsylvania: FAFSA deadline for most students",
              "date": "2027-05-01"
            },
            {
              "title": "Pennsylvania (community, trade and two-year schools): FAFSA deadline",
              "date": "2027-08-01"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Pennsylvania Higher Education Assistance Agency is Pennsylvania's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Pennsylvania Higher Education Assistance Agency",
            "url": "https://www.pheaa.org/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Pennsylvania Higher Education Assistance Agency",
          "url": "https://www.pheaa.org/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Pennsylvania",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/pa"
        }
      ]
    },
    {
      "key": "rhode-island-aid",
      "revision": 1,
      "topic": "paying",
      "region": "RI",
      "title": "Rhode Island aid",
      "summary": "Rhode Island's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Rhode Island's FAFSA date",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Rhode Island Office of the Postsecondary Commissioner is Rhode Island's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Rhode Island Office of the Postsecondary Commissioner",
            "url": "https://riopc.edu/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Rhode Island Office of the Postsecondary Commissioner",
          "url": "https://riopc.edu/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Rhode Island",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ri"
        }
      ]
    },
    {
      "key": "south-carolina-aid",
      "revision": 1,
      "topic": "paying",
      "region": "SC",
      "title": "South Carolina aid",
      "summary": "South Carolina's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "South Carolina's FAFSA date",
          "text": "Need-based grants: file as soon as you can after 1 October 2026; first come, first served. SC Tuition Grants (private colleges in South Carolina only): by 1 August 2027 (midnight Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "SC Tuition Grants: FAFSA deadline",
              "date": "2027-08-01"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "South Carolina Commission on Higher Education is South Carolina's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "South Carolina Commission on Higher Education",
            "url": "https://www.che.sc.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "South Carolina Commission on Higher Education",
          "url": "https://www.che.sc.gov/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for South Carolina",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/sc"
        }
      ]
    },
    {
      "key": "south-dakota-aid",
      "revision": 1,
      "topic": "paying",
      "region": "SD",
      "title": "South Dakota aid",
      "summary": "South Dakota's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "South Dakota's FAFSA date",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "South Dakota Board of Regents is South Dakota's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "South Dakota Board of Regents",
            "url": "https://sdbor.edu/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "South Dakota Board of Regents",
          "url": "https://sdbor.edu/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for South Dakota",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/sd"
        }
      ]
    },
    {
      "key": "tennessee-aid",
      "revision": 1,
      "topic": "paying",
      "region": "TN",
      "title": "Tennessee aid",
      "summary": "Tennessee's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Tennessee's FAFSA date",
          "text": "State grant: if you had it in 2026–27, file by 1 April 2027; other awards are first come, first served. Tennessee Promise: by 1 April 2027. Lottery scholarships: by 1 September 2027 for fall, 1 March 2028 for spring and 1 May 2028 for summer (midnight Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Tennessee state grant and Tennessee Promise: FAFSA deadline",
              "date": "2027-04-01"
            },
            {
              "title": "Tennessee lottery scholarships (fall): FAFSA deadline",
              "date": "2027-09-01"
            },
            {
              "title": "Tennessee lottery scholarships (spring): FAFSA deadline",
              "date": "2028-03-01"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Tennessee Higher Education Commission is Tennessee's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Tennessee Higher Education Commission",
            "url": "https://www.tn.gov/thec/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Tennessee Higher Education Commission",
          "url": "https://www.tn.gov/thec/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Tennessee",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/tn"
        }
      ]
    },
    {
      "key": "texas-aid",
      "revision": 1,
      "topic": "paying",
      "region": "TX",
      "title": "Texas aid",
      "summary": "Texas's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Texas's FAFSA date",
          "text": "File by 15 January 2027 for priority. Private and two-year schools may set other dates: ask your school.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Texas: FAFSA priority date",
              "date": "2027-01-15"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Texas Higher Education Coordinating Board is Texas's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Texas Higher Education Coordinating Board",
            "url": "https://www.highered.texas.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Texas Higher Education Coordinating Board",
          "url": "https://www.highered.texas.gov/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Texas",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/tx"
        }
      ]
    },
    {
      "key": "utah-aid",
      "revision": 1,
      "topic": "paying",
      "region": "UT",
      "title": "Utah aid",
      "summary": "Utah's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Utah's FAFSA date",
          "text": "Opportunity Scholarship: opportunityscholarship.org gives its FAFSA deadline. Other state aid: ask your school; money is given until it runs out.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Utah System of Higher Education is Utah's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Utah System of Higher Education",
            "url": "https://ushe.edu/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Utah System of Higher Education",
          "url": "https://ushe.edu/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Utah",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ut"
        }
      ]
    },
    {
      "key": "vermont-aid",
      "revision": 1,
      "topic": "paying",
      "region": "VT",
      "title": "Vermont aid",
      "summary": "Vermont's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Vermont's FAFSA date",
          "text": "File as soon as you can after 1 October 2026; money is given until it runs out. You may need more forms.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Vermont Student Assistance Corporation is Vermont's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Vermont Student Assistance Corporation",
            "url": "https://www.vsac.org/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Vermont Student Assistance Corporation",
          "url": "https://www.vsac.org/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Vermont",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/vt"
        }
      ]
    },
    {
      "key": "virginia-aid",
      "revision": 1,
      "topic": "paying",
      "region": "VA",
      "title": "Virginia aid",
      "summary": "Virginia's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Virginia's FAFSA date",
          "text": "File as soon as you can after 1 October 2026; deadlines vary by school. If you can't get federal aid but meet Virginia's rules, use the Virginia Alternative State Aid Application instead.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "State Council of Higher Education for Virginia is Virginia's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "State Council of Higher Education for Virginia",
            "url": "https://www.schev.edu/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "State Council of Higher Education for Virginia",
          "url": "https://www.schev.edu/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Virginia",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/va"
        }
      ]
    },
    {
      "key": "washington-aid",
      "revision": 1,
      "topic": "paying",
      "region": "WA",
      "title": "Washington aid",
      "summary": "Washington's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Washington's FAFSA date",
          "text": "File as soon as you can after 1 October 2026. If you can't get federal aid but meet Washington's rules, use the Washington Application for State Financial Aid (WASFA) instead.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Washington Student Achievement Council is Washington's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Washington Student Achievement Council",
            "url": "https://wsac.wa.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Washington Student Achievement Council",
          "url": "https://wsac.wa.gov/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Washington",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/wa"
        }
      ]
    },
    {
      "key": "west-virginia-aid",
      "revision": 1,
      "topic": "paying",
      "region": "WV",
      "title": "West Virginia aid",
      "summary": "West Virginia's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "West Virginia's FAFSA date",
          "text": "PROMISE Scholarship: file by 1 March 2027; new applicants also fill in a form at cfwv.com. WV Higher Education Grant and WV Invests Grant: by 15 April 2027 (WV Invests also needs a form at cfwv.com).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "West Virginia PROMISE Scholarship: FAFSA deadline",
              "date": "2027-03-01"
            },
            {
              "title": "West Virginia state grants: FAFSA deadline",
              "date": "2027-04-15"
            }
          ]
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "West Virginia Higher Education Policy Commission is West Virginia's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "West Virginia Higher Education Policy Commission",
            "url": "https://www.wvhepc.edu/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "West Virginia Higher Education Policy Commission",
          "url": "https://www.wvhepc.edu/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for West Virginia",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/wv"
        }
      ]
    },
    {
      "key": "wisconsin-aid",
      "revision": 1,
      "topic": "paying",
      "region": "WI",
      "title": "Wisconsin aid",
      "summary": "Wisconsin's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Wisconsin's FAFSA date",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Wisconsin Higher Educational Aids Board is Wisconsin's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Wisconsin Higher Educational Aids Board",
            "url": "https://heab.state.wi.us/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Wisconsin Higher Educational Aids Board",
          "url": "https://heab.state.wi.us/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Wisconsin",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/wi"
        }
      ]
    },
    {
      "key": "wyoming-aid",
      "revision": 1,
      "topic": "paying",
      "region": "WY",
      "title": "Wyoming aid",
      "summary": "Wyoming's FAFSA date and the office for its own grants and scholarships.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa-date",
          "title": "Wyoming's FAFSA date",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "state-aid-office",
          "title": "State grants and scholarships",
          "text": "Wyoming Community College Commission is Wyoming's higher education agency, as listed by the U.S. Department of Education. Ask it which state grants and scholarships you can get and how to apply.",
          "link": {
            "title": "Wyoming Community College Commission",
            "url": "https://communitycolleges.wy.edu/"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Wyoming Community College Commission",
          "url": "https://communitycolleges.wy.edu/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Wyoming",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/wy"
        }
      ]
    },
    {
      "key": "state-aid-deadlines-a-m",
      "revision": 1,
      "topic": "paying",
      "region": "US",
      "title": "State aid deadlines: Alabama to Mississippi",
      "summary": "Each state's own FAFSA date for 2027–28 aid, from StudentAid.gov's list. Many schools set earlier dates, so ask yours too.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        }
      ],
      "entries": [
        {
          "id": "alabama",
          "title": "Alabama",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "alaska",
          "title": "Alaska",
          "text": "Alaska Education Grant: file as soon as you can after 1 October 2026; money is given until it runs out. Alaska Performance Scholarship: file by 30 June 2027 for priority.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Alaska Performance Scholarship: FAFSA priority date",
              "date": "2027-06-30"
            }
          ]
        },
        {
          "id": "arizona",
          "title": "Arizona",
          "text": "Arizona Promise Program: file by 1 April 2027 for priority.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Arizona Promise Program: FAFSA priority date",
              "date": "2027-04-01"
            }
          ]
        },
        {
          "id": "arkansas",
          "title": "Arkansas",
          "text": "Governor's Scholars (Distinguished): file by 1 March 2027. Academic Challenge and Governor's Scholars (Non-Distinguished): by 1 July 2027. Arkansas Future Grant: by 1 July 2027 for the fall term, by 10 January 2028 for spring.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Arkansas Governor's Scholars (Distinguished): FAFSA deadline",
              "date": "2027-03-01"
            },
            {
              "title": "Arkansas Academic Challenge and Future Grant (fall): FAFSA deadline",
              "date": "2027-07-01"
            },
            {
              "title": "Arkansas Future Grant (spring): FAFSA deadline",
              "date": "2028-01-10"
            }
          ]
        },
        {
          "id": "california",
          "title": "California",
          "text": "Most state aid, including Cal Grant: file by 2 March 2027 (postmark date); for Cal Grant your school also sends your GPA by then. More community college Cal Grants: by 2 September 2027. If you can't use the FAFSA, California has its own form, the California Dream Act Application.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "California state aid and Cal Grant: FAFSA deadline",
              "date": "2027-03-02"
            },
            {
              "title": "California community college Cal Grant: FAFSA deadline",
              "date": "2027-09-02"
            }
          ]
        },
        {
          "id": "colorado",
          "title": "Colorado",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "connecticut",
          "title": "Connecticut",
          "text": "File by 15 February 2027 (midnight Central time) for priority. Your school may ask for more forms.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Connecticut: FAFSA priority date",
              "date": "2027-02-15"
            }
          ]
        },
        {
          "id": "delaware",
          "title": "Delaware",
          "text": "File by 15 May 2027 (midnight Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Delaware: FAFSA deadline",
              "date": "2027-05-15"
            }
          ]
        },
        {
          "id": "district-of-columbia",
          "title": "District of Columbia",
          "text": "File by 25 June 2027 for priority. DC Tuition Assistance Grant: finish the DC OneApp and send its papers by 1 July 2027.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "District of Columbia: FAFSA priority date",
              "date": "2027-06-25"
            },
            {
              "title": "DC Tuition Assistance Grant: DC OneApp priority date",
              "date": "2027-07-01"
            }
          ]
        },
        {
          "id": "florida",
          "title": "Florida",
          "text": "File by 15 May 2027 (the date your form is processed). Florida's own programs are under Florida aid.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Florida FAFSA deadline for 2027–28 aid",
              "date": "2027-05-15"
            }
          ]
        },
        {
          "id": "georgia",
          "title": "Georgia",
          "text": "File as soon as you can after 1 October 2026. GAfutures.org has Georgia's programs; you may need more forms.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "hawaii",
          "title": "Hawaii",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "idaho",
          "title": "Idaho",
          "text": "Opportunity Scholarship: file by 1 March 2027 (midnight Mountain time). You may need more forms.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Idaho Opportunity Scholarship: FAFSA deadline",
              "date": "2027-03-01"
            }
          ]
        },
        {
          "id": "illinois",
          "title": "Illinois",
          "text": "Monetary Award Program: file as soon as you can after 1 October 2026; money is given until it runs out. isac.org has more.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "indiana",
          "title": "Indiana",
          "text": "File by 15 April 2027 for the Adult Student Grant, Workforce Ready Grant, Frank O'Bannon Grant and 21st Century Scholarship.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Indiana state aid: FAFSA deadline",
              "date": "2027-04-15"
            }
          ]
        },
        {
          "id": "iowa",
          "title": "Iowa",
          "text": "File by 1 July 2027 (midnight Central time). Some programs have earlier dates: ask your school.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Iowa: FAFSA deadline",
              "date": "2027-07-01"
            }
          ]
        },
        {
          "id": "kansas",
          "title": "Kansas",
          "text": "File by 1 April 2027 (midnight Central time) for priority.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Kansas: FAFSA priority date",
              "date": "2027-04-01"
            }
          ]
        },
        {
          "id": "kentucky",
          "title": "Kentucky",
          "text": "File as soon as you can after 1 October 2026; money is given until it runs out.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "louisiana",
          "title": "Louisiana",
          "text": "File by 30 June 2028. The state suggests filing by 1 February 2027.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Louisiana: suggested FAFSA date",
              "date": "2027-02-01"
            },
            {
              "title": "Louisiana: FAFSA deadline",
              "date": "2028-06-30"
            }
          ]
        },
        {
          "id": "maine",
          "title": "Maine",
          "text": "File by 1 May 2027 (the date it is received).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Maine: FAFSA deadline",
              "date": "2027-05-01"
            }
          ]
        },
        {
          "id": "maryland",
          "title": "Maryland",
          "text": "Howard P. Rawlings Educational Excellence Awards: file by 1 March 2027 (the date it is received).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Maryland Educational Excellence Awards: FAFSA deadline",
              "date": "2027-03-01"
            }
          ]
        },
        {
          "id": "massachusetts",
          "title": "Massachusetts",
          "text": "File by 1 May 2027 (midnight Central time) for priority.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Massachusetts: FAFSA priority date",
              "date": "2027-05-01"
            }
          ]
        },
        {
          "id": "michigan",
          "title": "Michigan",
          "text": "Michigan Competitive Scholarship and Michigan Tuition Grant: file by 1 July 2027 (midnight Central time) for priority.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Michigan scholarships and grants: FAFSA priority date",
              "date": "2027-07-01"
            }
          ]
        },
        {
          "id": "minnesota",
          "title": "Minnesota",
          "text": "State Grant: file by the 30th day of your term. North Star Promise: file by 1 February 2027 for priority. Other aid: ask your school.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Minnesota North Star Promise: FAFSA priority date",
              "date": "2027-02-01"
            }
          ]
        },
        {
          "id": "mississippi",
          "title": "Mississippi",
          "text": "HELP Grant: file by 30 April 2027. MTAG and MESG grants: file by 15 October 2027 (both midnight Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Mississippi HELP Grant: FAFSA deadline",
              "date": "2027-04-30"
            },
            {
              "title": "Mississippi MTAG and MESG: FAFSA deadline",
              "date": "2027-10-15"
            }
          ]
        }
      ]
    },
    {
      "key": "state-aid-deadlines-m-w",
      "revision": 1,
      "topic": "paying",
      "region": "US",
      "title": "State aid deadlines: Missouri to Wyoming, and territories",
      "summary": "Each state's own FAFSA date for 2027–28 aid, from StudentAid.gov's list. Many schools set earlier dates, so ask yours too.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        }
      ],
      "entries": [
        {
          "id": "missouri",
          "title": "Missouri",
          "text": "File by 1 February 2027 for priority. Forms are taken until 1 April 2027 (midnight Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Missouri: FAFSA priority date",
              "date": "2027-02-01"
            },
            {
              "title": "Missouri: last day for the FAFSA",
              "date": "2027-04-01"
            }
          ]
        },
        {
          "id": "montana",
          "title": "Montana",
          "text": "File as soon as you can after 1 October 2026 for priority. You may need more forms: ask your school.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "nebraska",
          "title": "Nebraska",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "nevada",
          "title": "Nevada",
          "text": "Silver State Opportunity Grant: file as soon as you can after 1 October 2026; money is given until it runs out. Nevada Promise Scholarship: by 1 April 2027. Other aid: ask your school.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Nevada Promise Scholarship: FAFSA deadline",
              "date": "2027-04-01"
            }
          ]
        },
        {
          "id": "new-hampshire",
          "title": "New Hampshire",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "new-jersey",
          "title": "New Jersey",
          "text": "Tuition Aid Grant: if you had it in 2026–27, file by 15 April 2027. Everyone else: by 15 September 2027 for fall and spring, or by 15 February 2028 for spring only (11 p.m. Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "New Jersey Tuition Aid Grant (renewing): FAFSA deadline",
              "date": "2027-04-15"
            },
            {
              "title": "New Jersey Tuition Aid Grant (fall and spring): FAFSA deadline",
              "date": "2027-09-15"
            },
            {
              "title": "New Jersey Tuition Aid Grant (spring only): FAFSA deadline",
              "date": "2028-02-15"
            }
          ]
        },
        {
          "id": "new-mexico",
          "title": "New Mexico",
          "text": "No state FAFSA deadline is listed for 2027–28; priority dates vary by school. Ask the financial aid office at your school; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "new-york",
          "title": "New York",
          "text": "File by 30 June 2028 (midnight Central time). You may need more forms.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "New York: FAFSA deadline",
              "date": "2028-06-30"
            }
          ]
        },
        {
          "id": "north-carolina",
          "title": "North Carolina",
          "text": "Priority dates depend on your school: private schools, as soon as you can after 1 October 2026; UNC System schools and community colleges, by 1 June 2027. Money is given until it runs out. CFNC.org has more.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "North Carolina UNC System and community colleges: FAFSA priority date",
              "date": "2027-06-01"
            }
          ]
        },
        {
          "id": "north-dakota",
          "title": "North Dakota",
          "text": "File as soon as you can after 1 October 2026; money is given until it runs out.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "ohio",
          "title": "Ohio",
          "text": "File by 1 October 2027 (midnight Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Ohio: FAFSA deadline",
              "date": "2027-10-01"
            }
          ]
        },
        {
          "id": "oklahoma",
          "title": "Oklahoma",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "oregon",
          "title": "Oregon",
          "text": "Oregon Opportunity Grant: file the FAFSA or the Oregon Student Aid Application as soon as you can after 1 October 2026; money is given until it runs out. OSAC private scholarships: by 1 March 2027. Oregon Promise and other state grants: ask Oregon's Office of Student Access and Completion.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Oregon OSAC scholarships: FAFSA deadline",
              "date": "2027-03-01"
            }
          ]
        },
        {
          "id": "pennsylvania",
          "title": "Pennsylvania",
          "text": "Most students: file by 1 May 2027. First-time applicants at a community college, business, trade or technical school, hospital school of nursing, open-admission college or two-year program that doesn't transfer: by 1 August 2027.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Pennsylvania: FAFSA deadline for most students",
              "date": "2027-05-01"
            },
            {
              "title": "Pennsylvania (community, trade and two-year schools): FAFSA deadline",
              "date": "2027-08-01"
            }
          ]
        },
        {
          "id": "rhode-island",
          "title": "Rhode Island",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "south-carolina",
          "title": "South Carolina",
          "text": "Need-based grants: file as soon as you can after 1 October 2026; first come, first served. SC Tuition Grants (private colleges in South Carolina only): by 1 August 2027 (midnight Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "SC Tuition Grants: FAFSA deadline",
              "date": "2027-08-01"
            }
          ]
        },
        {
          "id": "south-dakota",
          "title": "South Dakota",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "tennessee",
          "title": "Tennessee",
          "text": "State grant: if you had it in 2026–27, file by 1 April 2027; other awards are first come, first served. Tennessee Promise: by 1 April 2027. Lottery scholarships: by 1 September 2027 for fall, 1 March 2028 for spring and 1 May 2028 for summer (midnight Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Tennessee state grant and Tennessee Promise: FAFSA deadline",
              "date": "2027-04-01"
            },
            {
              "title": "Tennessee lottery scholarships (fall): FAFSA deadline",
              "date": "2027-09-01"
            },
            {
              "title": "Tennessee lottery scholarships (spring): FAFSA deadline",
              "date": "2028-03-01"
            }
          ]
        },
        {
          "id": "texas",
          "title": "Texas",
          "text": "File by 15 January 2027 for priority. Private and two-year schools may set other dates: ask your school.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Texas: FAFSA priority date",
              "date": "2027-01-15"
            }
          ]
        },
        {
          "id": "utah",
          "title": "Utah",
          "text": "Opportunity Scholarship: opportunityscholarship.org gives its FAFSA deadline. Other state aid: ask your school; money is given until it runs out.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "vermont",
          "title": "Vermont",
          "text": "File as soon as you can after 1 October 2026; money is given until it runs out. You may need more forms.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "virginia",
          "title": "Virginia",
          "text": "File as soon as you can after 1 October 2026; deadlines vary by school. If you can't get federal aid but meet Virginia's rules, use the Virginia Alternative State Aid Application instead.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "washington",
          "title": "Washington",
          "text": "File as soon as you can after 1 October 2026. If you can't get federal aid but meet Washington's rules, use the Washington Application for State Financial Aid (WASFA) instead.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "west-virginia",
          "title": "West Virginia",
          "text": "PROMISE Scholarship: file by 1 March 2027; new applicants also fill in a form at cfwv.com. WV Higher Education Grant and WV Invests Grant: by 15 April 2027 (WV Invests also needs a form at cfwv.com).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "West Virginia PROMISE Scholarship: FAFSA deadline",
              "date": "2027-03-01"
            },
            {
              "title": "West Virginia state grants: FAFSA deadline",
              "date": "2027-04-15"
            }
          ]
        },
        {
          "id": "wisconsin",
          "title": "Wisconsin",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "wyoming",
          "title": "Wyoming",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "territories",
          "title": "U.S. territories and freely associated states",
          "text": "Puerto Rico, Guam, the U.S. Virgin Islands, American Samoa, Micronesia and Palau list no deadline: ask your school. The Marshall Islands and the Northern Mariana Islands: file as soon as you can after 1 October 2026.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        }
      ]
    },
    {
      "key": "aid-finders",
      "revision": 1,
      "topic": "paying",
      "region": "US",
      "title": "Where to look for more",
      "summary": "Free places to find more money for school. LearningApp does not list private scholarships or say who qualifies.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "school-aid-office",
          "title": "Your school's financial aid office",
          "text": "The office at the school you plan to attend decides most of your aid, knows its own scholarships and deadlines, and helps for free."
        },
        {
          "id": "scholarship-finder",
          "title": "CareerOneStop Scholarship Finder",
          "text": "A free scholarship search from CareerOneStop, sponsored by the U.S. Department of Labor. Check each scholarship's rules on the sponsor's own site.",
          "link": {
            "title": "CareerOneStop: Scholarship Finder",
            "url": "https://www.careeronestop.org/Toolkit/Training/find-scholarships.aspx"
          }
        },
        {
          "id": "state-aid-agency",
          "title": "Florida's student aid office",
          "text": "The Office of Student Financial Assistance runs Florida's scholarships and grants and answers questions about them.",
          "link": {
            "title": "Florida OSFA: Florida Student Scholarship and Grant Programs",
            "url": "https://www.floridastudentfinancialaidsg.org/SAPHome/SAPHome"
          }
        }
      ],
      "sources": [
        {
          "title": "CareerOneStop: Scholarship Finder",
          "url": "https://www.careeronestop.org/Toolkit/Training/find-scholarships.aspx"
        },
        {
          "title": "Florida OSFA: Florida Student Scholarship and Grant Programs",
          "url": "https://www.floridastudentfinancialaidsg.org/SAPHome/SAPHome"
        }
      ]
    },
    {
      "key": "aid-scam-rules",
      "revision": 1,
      "topic": "paying",
      "region": "US",
      "title": "Spot a scholarship or aid scam",
      "summary": "Rules from the Federal Trade Commission. They apply to every offer, however official it looks.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "never-pay",
          "title": "Never pay to apply",
          "text": "Never pay to apply for a scholarship, and never pay anyone to fill in or send your FAFSA. A \"processing fee\" or \"redemption fee\" means walk away."
        },
        {
          "id": "keep-login",
          "title": "Keep your login to yourself",
          "text": "Never share your StudentAid.gov username and password (your FSA ID) with anyone, including companies or consultants. Only you and your family fill in your FAFSA."
        },
        {
          "id": "warning-words",
          "title": "Warning words",
          "text": "It is a scam if they say the scholarship is guaranteed or your money back, that you can't get this information anywhere else, that they need your card or bank number to hold it, or that you are a finalist in a contest you never entered."
        },
        {
          "id": "seminars",
          "title": "Seminars and pressure",
          "text": "Don't pay at a seminar or under pressure. Look the company up with the words \"complaint\" and \"scam\" first, and ask a school counselor or financial aid office, who help for free."
        },
        {
          "id": "report",
          "title": "Report it",
          "text": "Report a scam to the FTC at ReportFraud.ftc.gov.",
          "link": {
            "title": "FTC: ReportFraud.ftc.gov",
            "url": "https://reportfraud.ftc.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "FTC: How To Avoid Scholarship and Financial Aid Scams",
          "url": "https://consumer.ftc.gov/articles/how-avoid-scholarship-and-financial-aid-scams"
        },
        {
          "title": "FTC: ReportFraud.ftc.gov",
          "url": "https://reportfraud.ftc.gov/"
        }
      ]
    },
    {
      "key": "training-finders",
      "revision": 2,
      "topic": "training",
      "region": "US",
      "title": "Find training and apprenticeships",
      "summary": "Free official places to find training, apprenticeships and help near you. LearningApp does not rank programs or say who qualifies.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-finder",
          "title": "Apprenticeship Finder",
          "text": "Apprenticeships are paid jobs with training. The U.S. Department of Labor's finder searches open apprenticeship jobs by job or place. You apply with the employer.",
          "link": {
            "title": "Apprenticeship.gov: Apprenticeship Finder",
            "url": "https://www.apprenticeship.gov/apprenticeship-job-finder"
          }
        },
        {
          "id": "training-programs",
          "title": "Training programs with results",
          "text": "Programs that states approved for job-training funds, with how many people finished and found work. Search by program or place, then ask the provider or your American Job Center about costs and help paying.",
          "link": {
            "title": "TrainingProviderResults.gov",
            "url": "https://www.trainingproviderresults.gov/"
          },
          "fallback": "If the link doesn't open, search for TrainingProviderResults.gov, or ask your American Job Center for the approved training list in your state."
        },
        {
          "id": "apprenticeship-offices",
          "title": "Apprenticeship offices",
          "text": "The U.S. Department of Labor lists its apprenticeship offices by state. Some states, Florida among them, run their own apprenticeship agency.",
          "link": {
            "title": "Apprenticeship.gov: State Offices",
            "url": "https://www.apprenticeship.gov/about-us/state-office"
          }
        },
        {
          "id": "job-centers",
          "title": "American Job Centers",
          "text": "Free local centers that help with job searches, training and résumés. Find the nearest one by city, state or ZIP code.",
          "link": {
            "title": "CareerOneStop: American Job Center Finder",
            "url": "https://www.careeronestop.org/LocalHelp/AmericanJobCenters/find-american-job-centers.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Apprenticeship Finder",
          "url": "https://www.apprenticeship.gov/apprenticeship-job-finder"
        },
        {
          "title": "TrainingProviderResults.gov",
          "url": "https://www.trainingproviderresults.gov/"
        },
        {
          "title": "Apprenticeship.gov: State Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        },
        {
          "title": "CareerOneStop: American Job Center Finder",
          "url": "https://www.careeronestop.org/LocalHelp/AmericanJobCenters/find-american-job-centers.aspx"
        }
      ]
    },
    {
      "key": "florida-training",
      "revision": 1,
      "topic": "training",
      "region": "FL",
      "title": "Training help in Florida",
      "summary": "Florida's own offices for apprenticeships and career help.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "florida-apprenticeship-office",
          "title": "Florida's apprenticeship office",
          "text": "The Florida Department of Education's Office of Apprenticeship is Florida's official apprenticeship agency. Its page links a map of registered apprenticeship programs and the staff for each region.",
          "link": {
            "title": "Florida Department of Education: Registered Apprenticeship Programs",
            "url": "https://www.fldoe.org/academics/career-adult-edu/apprenticeship-programs/"
          }
        },
        {
          "id": "careersource-florida",
          "title": "CareerSource Florida career centers",
          "text": "Florida's network of local career centers helps with job searches, training and résumés, online, by phone or by appointment.",
          "link": {
            "title": "CareerSource Florida: Career Services",
            "url": "https://careersourceflorida.com/career-services/"
          }
        }
      ],
      "sources": [
        {
          "title": "Florida Department of Education: Registered Apprenticeship Programs",
          "url": "https://www.fldoe.org/academics/career-adult-edu/apprenticeship-programs/"
        },
        {
          "title": "CareerSource Florida: Career Services",
          "url": "https://careersourceflorida.com/career-services/"
        }
      ]
    },
    {
      "key": "alabama-training",
      "revision": 1,
      "topic": "training",
      "region": "AL",
      "title": "Training help in Alabama",
      "summary": "Who runs registered apprenticeships in Alabama.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Alabama",
          "text": "Apprenticeship.gov lists Alabama Office of Apprenticeship as the apprenticeship office for Alabama. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Alabama Office of Apprenticeship",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlqAAB"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Alabama Office of Apprenticeship",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlqAAB"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "alaska-training",
      "revision": 1,
      "topic": "training",
      "region": "AK",
      "title": "Training help in Alaska",
      "summary": "Who runs registered apprenticeships in Alaska.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Alaska",
          "text": "Apprenticeship.gov lists Alaska Apprenticeship Office as the apprenticeship office for Alaska. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Alaska Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevX3AAJ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Alaska Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevX3AAJ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "arizona-training",
      "revision": 1,
      "topic": "training",
      "region": "AZ",
      "title": "Training help in Arizona",
      "summary": "Who runs registered apprenticeships in Arizona.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Arizona",
          "text": "Apprenticeship.gov lists Arizona State Apprenticeship Agency as the apprenticeship office for Arizona. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Arizona State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevX5AAJ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Arizona State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevX5AAJ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "arkansas-training",
      "revision": 1,
      "topic": "training",
      "region": "AR",
      "title": "Training help in Arkansas",
      "summary": "Who runs registered apprenticeships in Arkansas.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Arkansas",
          "text": "Apprenticeship.gov lists Arkansas Apprenticeship Office as the apprenticeship office for Arkansas. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Arkansas Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevX4AAJ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Arkansas Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevX4AAJ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "california-training",
      "revision": 1,
      "topic": "training",
      "region": "CA",
      "title": "Training help in California",
      "summary": "Who runs registered apprenticeships in California.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in California",
          "text": "Apprenticeship.gov lists California Apprenticeship Office as the apprenticeship office for California. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: California Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevX6AAJ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: California Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevX6AAJ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "colorado-training",
      "revision": 1,
      "topic": "training",
      "region": "CO",
      "title": "Training help in Colorado",
      "summary": "Who runs registered apprenticeships in Colorado.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Colorado",
          "text": "Apprenticeship.gov lists Colorado State Apprenticeship Agency as the apprenticeship office for Colorado. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Colorado State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BuyXAAAZ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Colorado State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BuyXAAAZ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "connecticut-training",
      "revision": 1,
      "topic": "training",
      "region": "CT",
      "title": "Training help in Connecticut",
      "summary": "Who runs registered apprenticeships in Connecticut.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Connecticut",
          "text": "Apprenticeship.gov lists Connecticut State Apprenticeship Agency as the apprenticeship office for Connecticut. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Connecticut State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevX8AAJ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Connecticut State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevX8AAJ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "delaware-training",
      "revision": 1,
      "topic": "training",
      "region": "DE",
      "title": "Training help in Delaware",
      "summary": "Who runs registered apprenticeships in Delaware.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Delaware",
          "text": "Apprenticeship.gov lists Delaware State Apprenticeship Agency as the apprenticeship office for Delaware. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Delaware State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevXAAAZ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Delaware State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevXAAAZ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "district-of-columbia-training",
      "revision": 1,
      "topic": "training",
      "region": "DC",
      "title": "Training help in the District of Columbia",
      "summary": "Who runs registered apprenticeships in the District of Columbia.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in the District of Columbia",
          "text": "Apprenticeship.gov lists District of Columbia State Apprenticeship Agency as the apprenticeship office for the District of Columbia. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: District of Columbia State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevX9AAJ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: District of Columbia State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevX9AAJ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "georgia-training",
      "revision": 1,
      "topic": "training",
      "region": "GA",
      "title": "Training help in Georgia",
      "summary": "Who runs registered apprenticeships in Georgia.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Georgia",
          "text": "Apprenticeship.gov lists Georgia Apprenticeship Office as the apprenticeship office for Georgia. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Georgia Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevXCAAZ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Georgia Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevXCAAZ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "hawaii-training",
      "revision": 1,
      "topic": "training",
      "region": "HI",
      "title": "Training help in Hawaii",
      "summary": "Who runs registered apprenticeships in Hawaii.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Hawaii",
          "text": "Apprenticeship.gov lists Hawaii State Apprenticeship Agency as the apprenticeship office for Hawaii. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Hawaii State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevVaAAJ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Hawaii State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevVaAAJ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "idaho-training",
      "revision": 1,
      "topic": "training",
      "region": "ID",
      "title": "Training help in Idaho",
      "summary": "Who runs registered apprenticeships in Idaho.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Idaho",
          "text": "Apprenticeship.gov lists Idaho Apprenticeship Office as the apprenticeship office for Idaho. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Idaho Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevXFAAZ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Idaho Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevXFAAZ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "illinois-training",
      "revision": 1,
      "topic": "training",
      "region": "IL",
      "title": "Training help in Illinois",
      "summary": "Who runs registered apprenticeships in Illinois.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Illinois",
          "text": "Apprenticeship.gov lists Illinois Apprenticeship Office as the apprenticeship office for Illinois. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Illinois Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevX0AAJ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Illinois Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevX0AAJ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "indiana-training",
      "revision": 1,
      "topic": "training",
      "region": "IN",
      "title": "Training help in Indiana",
      "summary": "Who runs registered apprenticeships in Indiana.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Indiana",
          "text": "Apprenticeship.gov lists Indiana Apprenticeship Office as the apprenticeship office for Indiana. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Indiana Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevXGAAZ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Indiana Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevXGAAZ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "iowa-training",
      "revision": 1,
      "topic": "training",
      "region": "IA",
      "title": "Training help in Iowa",
      "summary": "Who runs registered apprenticeships in Iowa.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Iowa",
          "text": "Apprenticeship.gov lists Iowa Apprenticeship Office as the apprenticeship office for Iowa. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Iowa Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevXEAAZ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Iowa Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevXEAAZ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "kansas-training",
      "revision": 1,
      "topic": "training",
      "region": "KS",
      "title": "Training help in Kansas",
      "summary": "Who runs registered apprenticeships in Kansas.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Kansas",
          "text": "Apprenticeship.gov lists Kansas State Apprenticeship Agency as the apprenticeship office for Kansas. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Kansas State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevVbAAJ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Kansas State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevVbAAJ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "kentucky-training",
      "revision": 1,
      "topic": "training",
      "region": "KY",
      "title": "Training help in Kentucky",
      "summary": "Who runs registered apprenticeships in Kentucky.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Kentucky",
          "text": "Apprenticeship.gov lists Kentucky State Apprenticeship Agency as the apprenticeship office for Kentucky. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Kentucky State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlXAAR"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Kentucky State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlXAAR"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "louisiana-training",
      "revision": 1,
      "topic": "training",
      "region": "LA",
      "title": "Training help in Louisiana",
      "summary": "Who runs registered apprenticeships in Louisiana.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Louisiana",
          "text": "Apprenticeship.gov lists Louisiana State Apprenticeship Agency as the apprenticeship office for Louisiana. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Louisiana State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlYAAR"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Louisiana State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlYAAR"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "maine-training",
      "revision": 1,
      "topic": "training",
      "region": "ME",
      "title": "Training help in Maine",
      "summary": "Who runs registered apprenticeships in Maine.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Maine",
          "text": "Apprenticeship.gov lists Maine State Apprenticeship Agency as the apprenticeship office for Maine. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Maine State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevXHAAZ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Maine State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevXHAAZ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "maryland-training",
      "revision": 1,
      "topic": "training",
      "region": "MD",
      "title": "Training help in Maryland",
      "summary": "Who runs registered apprenticeships in Maryland.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Maryland",
          "text": "Apprenticeship.gov lists Maryland State Apprenticeship Agency as the apprenticeship office for Maryland. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Maryland State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlaAAB"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Maryland State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlaAAB"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "massachusetts-training",
      "revision": 1,
      "topic": "training",
      "region": "MA",
      "title": "Training help in Massachusetts",
      "summary": "Who runs registered apprenticeships in Massachusetts.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Massachusetts",
          "text": "Apprenticeship.gov lists Massachusetts State Apprenticeship Agency as the apprenticeship office for Massachusetts. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Massachusetts State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlZAAR"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Massachusetts State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlZAAR"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "michigan-training",
      "revision": 1,
      "topic": "training",
      "region": "MI",
      "title": "Training help in Michigan",
      "summary": "Who runs registered apprenticeships in Michigan.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Michigan",
          "text": "Apprenticeship.gov lists Michigan Apprenticeship Office as the apprenticeship office for Michigan. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Michigan Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevlbAAB"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Michigan Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevlbAAB"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "minnesota-training",
      "revision": 1,
      "topic": "training",
      "region": "MN",
      "title": "Training help in Minnesota",
      "summary": "Who runs registered apprenticeships in Minnesota.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Minnesota",
          "text": "Apprenticeship.gov lists Minnesota State Apprenticeship Agency as the apprenticeship office for Minnesota. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Minnesota State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevXIAAZ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Minnesota State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevXIAAZ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "mississippi-training",
      "revision": 1,
      "topic": "training",
      "region": "MS",
      "title": "Training help in Mississippi",
      "summary": "Who runs registered apprenticeships in Mississippi.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Mississippi",
          "text": "Apprenticeship.gov lists Mississippi Apprenticeship Office as the apprenticeship office for Mississippi. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Mississippi Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevXJAAZ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Mississippi Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevXJAAZ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "missouri-training",
      "revision": 1,
      "topic": "training",
      "region": "MO",
      "title": "Training help in Missouri",
      "summary": "Who runs registered apprenticeships in Missouri.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Missouri",
          "text": "Apprenticeship.gov lists Missouri Apprenticeship Office as the apprenticeship office for Missouri. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Missouri Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevX1AAJ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Missouri Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevX1AAJ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "montana-training",
      "revision": 1,
      "topic": "training",
      "region": "MT",
      "title": "Training help in Montana",
      "summary": "Who runs registered apprenticeships in Montana.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Montana",
          "text": "Apprenticeship.gov lists Montana State Apprenticeship Agency as the apprenticeship office for Montana. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Montana State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevXKAAZ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Montana State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevXKAAZ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "nebraska-training",
      "revision": 1,
      "topic": "training",
      "region": "NE",
      "title": "Training help in Nebraska",
      "summary": "Who runs registered apprenticeships in Nebraska.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Nebraska",
          "text": "Apprenticeship.gov lists Nebraska Apprenticeship Office as the apprenticeship office for Nebraska. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Nebraska Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevXLAAZ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Nebraska Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevXLAAZ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "nevada-training",
      "revision": 1,
      "topic": "training",
      "region": "NV",
      "title": "Training help in Nevada",
      "summary": "Who runs registered apprenticeships in Nevada.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Nevada",
          "text": "Apprenticeship.gov lists Nevada State Apprenticeship Agency as the apprenticeship office for Nevada. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Nevada State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlfAAB"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Nevada State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlfAAB"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "new-hampshire-training",
      "revision": 1,
      "topic": "training",
      "region": "NH",
      "title": "Training help in New Hampshire",
      "summary": "Who runs registered apprenticeships in New Hampshire.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in New Hampshire",
          "text": "Apprenticeship.gov lists New Hampshire Apprenticeship Office as the apprenticeship office for New Hampshire. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: New Hampshire Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevleAAB"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: New Hampshire Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevleAAB"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "new-jersey-training",
      "revision": 1,
      "topic": "training",
      "region": "NJ",
      "title": "Training help in New Jersey",
      "summary": "Who runs registered apprenticeships in New Jersey.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in New Jersey",
          "text": "Apprenticeship.gov lists New Jersey Apprenticeship Office as the apprenticeship office for New Jersey. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: New Jersey Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevXMAAZ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: New Jersey Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevXMAAZ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "new-mexico-training",
      "revision": 1,
      "topic": "training",
      "region": "NM",
      "title": "Training help in New Mexico",
      "summary": "Who runs registered apprenticeships in New Mexico.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in New Mexico",
          "text": "Apprenticeship.gov lists New Mexico State Apprenticeship Agency as the apprenticeship office for New Mexico. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: New Mexico State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevXNAAZ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: New Mexico State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevXNAAZ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "new-york-training",
      "revision": 1,
      "topic": "training",
      "region": "NY",
      "title": "Training help in New York",
      "summary": "Who runs registered apprenticeships in New York.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in New York",
          "text": "Apprenticeship.gov lists New York State Apprenticeship Agency as the apprenticeship office for New York. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: New York State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlgAAB"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: New York State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlgAAB"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "north-carolina-training",
      "revision": 1,
      "topic": "training",
      "region": "NC",
      "title": "Training help in North Carolina",
      "summary": "Who runs registered apprenticeships in North Carolina.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in North Carolina",
          "text": "Apprenticeship.gov lists North Carolina State Apprenticeship Agency as the apprenticeship office for North Carolina. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: North Carolina State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlcAAB"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: North Carolina State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlcAAB"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "north-dakota-training",
      "revision": 1,
      "topic": "training",
      "region": "ND",
      "title": "Training help in North Dakota",
      "summary": "Who runs registered apprenticeships in North Dakota.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in North Dakota",
          "text": "Apprenticeship.gov lists North Dakota Apprenticeship Office as the apprenticeship office for North Dakota. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: North Dakota Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevldAAB"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: North Dakota Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevldAAB"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "ohio-training",
      "revision": 1,
      "topic": "training",
      "region": "OH",
      "title": "Training help in Ohio",
      "summary": "Who runs registered apprenticeships in Ohio.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Ohio",
          "text": "Apprenticeship.gov lists Ohio State Apprenticeship Agency as the apprenticeship office for Ohio. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Ohio State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevXPAAZ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Ohio State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevXPAAZ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "oklahoma-training",
      "revision": 1,
      "topic": "training",
      "region": "OK",
      "title": "Training help in Oklahoma",
      "summary": "Who runs registered apprenticeships in Oklahoma.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Oklahoma",
          "text": "Apprenticeship.gov lists Oklahoma Apprenticeship Office as the apprenticeship office for Oklahoma. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Oklahoma Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevXQAAZ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Oklahoma Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevXQAAZ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "oregon-training",
      "revision": 1,
      "topic": "training",
      "region": "OR",
      "title": "Training help in Oregon",
      "summary": "Who runs registered apprenticeships in Oregon.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Oregon",
          "text": "Apprenticeship.gov lists Oregon State Apprenticeship Agency as the apprenticeship office for Oregon. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Oregon State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevXRAAZ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Oregon State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevXRAAZ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "pennsylvania-training",
      "revision": 1,
      "topic": "training",
      "region": "PA",
      "title": "Training help in Pennsylvania",
      "summary": "Who runs registered apprenticeships in Pennsylvania.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Pennsylvania",
          "text": "Apprenticeship.gov lists Pennsylvania State Apprenticeship Agency as the apprenticeship office for Pennsylvania. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Pennsylvania State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlhAAB"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Pennsylvania State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlhAAB"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "rhode-island-training",
      "revision": 1,
      "topic": "training",
      "region": "RI",
      "title": "Training help in Rhode Island",
      "summary": "Who runs registered apprenticeships in Rhode Island.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Rhode Island",
          "text": "Apprenticeship.gov lists Rhode Island State Apprenticeship Agency as the apprenticeship office for Rhode Island. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Rhode Island State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevXTAAZ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Rhode Island State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevXTAAZ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "south-carolina-training",
      "revision": 1,
      "topic": "training",
      "region": "SC",
      "title": "Training help in South Carolina",
      "summary": "Who runs registered apprenticeships in South Carolina.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in South Carolina",
          "text": "Apprenticeship.gov lists South Carolina Apprenticeship Office as the apprenticeship office for South Carolina. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: South Carolina Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevljAAB"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: South Carolina Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevljAAB"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "south-dakota-training",
      "revision": 1,
      "topic": "training",
      "region": "SD",
      "title": "Training help in South Dakota",
      "summary": "Who runs registered apprenticeships in South Dakota.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in South Dakota",
          "text": "Apprenticeship.gov lists South Dakota Apprenticeship Office as the apprenticeship office for South Dakota. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: South Dakota Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevlkAAB"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: South Dakota Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevlkAAB"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "tennessee-training",
      "revision": 1,
      "topic": "training",
      "region": "TN",
      "title": "Training help in Tennessee",
      "summary": "Who runs registered apprenticeships in Tennessee.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Tennessee",
          "text": "Apprenticeship.gov lists Tennessee State Apprenticeship Agency as the apprenticeship office for Tennessee. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Tennessee State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevluAAB"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Tennessee State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevluAAB"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "texas-training",
      "revision": 1,
      "topic": "training",
      "region": "TX",
      "title": "Training help in Texas",
      "summary": "Who runs registered apprenticeships in Texas.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Texas",
          "text": "Apprenticeship.gov lists Texas Office of Apprenticeship as the apprenticeship office for Texas. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Texas Office of Apprenticeship",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevXaAAJ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Texas Office of Apprenticeship",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevXaAAJ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "utah-training",
      "revision": 1,
      "topic": "training",
      "region": "UT",
      "title": "Training help in Utah",
      "summary": "Who runs registered apprenticeships in Utah.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Utah",
          "text": "Apprenticeship.gov lists Utah Apprenticeship Office as the apprenticeship office for Utah. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Utah Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevXUAAZ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Utah Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevXUAAZ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "vermont-training",
      "revision": 1,
      "topic": "training",
      "region": "VT",
      "title": "Training help in Vermont",
      "summary": "Who runs registered apprenticeships in Vermont.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Vermont",
          "text": "Apprenticeship.gov lists Vermont State Apprenticeship Agency as the apprenticeship office for Vermont. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Vermont State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlnAAB"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Vermont State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlnAAB"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "virginia-training",
      "revision": 1,
      "topic": "training",
      "region": "VA",
      "title": "Training help in Virginia",
      "summary": "Who runs registered apprenticeships in Virginia.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Virginia",
          "text": "Apprenticeship.gov lists Virginia State Apprenticeship Agency as the apprenticeship office for Virginia. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Virginia State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlmAAB"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Virginia State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevlmAAB"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "washington-training",
      "revision": 1,
      "topic": "training",
      "region": "WA",
      "title": "Training help in Washington",
      "summary": "Who runs registered apprenticeships in Washington.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Washington",
          "text": "Apprenticeship.gov lists Washington State Apprenticeship Agency as the apprenticeship office for Washington. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Washington State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevloAAB"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Washington State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevloAAB"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "west-virginia-training",
      "revision": 1,
      "topic": "training",
      "region": "WV",
      "title": "Training help in West Virginia",
      "summary": "Who runs registered apprenticeships in West Virginia.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in West Virginia",
          "text": "Apprenticeship.gov lists West Virginia Apprenticeship Office as the apprenticeship office for West Virginia. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: West Virginia Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevlpAAB"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: West Virginia Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevlpAAB"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "wisconsin-training",
      "revision": 1,
      "topic": "training",
      "region": "WI",
      "title": "Training help in Wisconsin",
      "summary": "Who runs registered apprenticeships in Wisconsin.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Wisconsin",
          "text": "Apprenticeship.gov lists Wisconsin State Apprenticeship Agency as the apprenticeship office for Wisconsin. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Wisconsin State Apprenticeship Agency",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevXWAAZ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Wisconsin State Apprenticeship Agency",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-saa_0013d00000BevXWAAZ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "wyoming-training",
      "revision": 1,
      "topic": "training",
      "region": "WY",
      "title": "Training help in Wyoming",
      "summary": "Who runs registered apprenticeships in Wyoming.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-office",
          "title": "Apprenticeships in Wyoming",
          "text": "Apprenticeship.gov lists Wyoming Apprenticeship Office as the apprenticeship office for Wyoming. Its page says how to reach it.",
          "link": {
            "title": "Apprenticeship.gov: Wyoming Apprenticeship Office",
            "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevXXAAZ"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Wyoming Apprenticeship Office",
          "url": "https://www.apprenticeship.gov/partner-finder/profile?id=partner-salesforce-oa_0013d00000BevXXAAZ"
        },
        {
          "title": "Apprenticeship.gov: State Apprenticeship Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        }
      ]
    },
    {
      "key": "job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "US",
      "title": "Official places to look for jobs",
      "summary": "Free job searches run by the government, and how to spot a fake job.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "usajobs",
          "title": "USAJOBS",
          "text": "The federal government's official job site. Applying for a federal job is always free.",
          "link": {
            "title": "USAJOBS: the federal government's official employment site",
            "url": "https://www.usajobs.gov/"
          },
          "fallback": "If the link doesn't open, search for USAJOBS and check that the address ends in .gov."
        },
        {
          "id": "careeronestop-job-finder",
          "title": "CareerOneStop Job Finder",
          "text": "A job search from CareerOneStop, sponsored by the U.S. Department of Labor. Postings come from employers and state job banks, are checked by the National Labor Exchange, and link to where you apply.",
          "link": {
            "title": "CareerOneStop: Job Finder",
            "url": "https://www.careeronestop.org/Toolkit/Jobs/find-jobs.aspx"
          },
          "fallback": "If the link doesn't open, go to careeronestop.org and choose Jobs, then Job Finder."
        },
        {
          "id": "job-scams",
          "title": "Signs of a job scam",
          "text": "Honest employers never ask you to pay to get a job. If someone sends you a check and asks you to keep part and send the rest back, it is a scam: the check will bounce and you will owe the bank.",
          "link": {
            "title": "FTC Consumer Advice: Job Scams",
            "url": "https://consumer.ftc.gov/articles/job-scams"
          },
          "fallback": "If the link doesn't open, search for job scams on consumer.ftc.gov, the Federal Trade Commission's site."
        }
      ],
      "sources": [
        {
          "title": "USAJOBS: the federal government's official employment site",
          "url": "https://www.usajobs.gov/"
        },
        {
          "title": "CareerOneStop: Job Finder",
          "url": "https://www.careeronestop.org/Toolkit/Jobs/find-jobs.aspx"
        },
        {
          "title": "FTC Consumer Advice: Job Scams",
          "url": "https://consumer.ftc.gov/articles/job-scams"
        }
      ]
    },
    {
      "key": "florida-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "FL",
      "title": "Jobs in Florida",
      "summary": "Florida's own job site and career centers.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "employ-florida",
          "title": "Employ Florida",
          "text": "Florida's online job and career help, run by FloridaCommerce and CareerSource Florida with about 100 career centers around the state.",
          "link": {
            "title": "Employ Florida",
            "url": "https://www.employflorida.com/"
          },
          "fallback": "If the link doesn't open, search for Employ Florida, or call 1-800-438-4128."
        }
      ],
      "sources": [
        {
          "title": "Employ Florida",
          "url": "https://www.employflorida.com/"
        }
      ]
    },
    {
      "key": "alabama-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "AL",
      "title": "Jobs in Alabama",
      "summary": "Alabama's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Alabama's job bank",
          "text": "Alabama's official job bank, as listed by CareerOneStop. Search jobs posted in Alabama.",
          "link": {
            "title": "Alabama job bank",
            "url": "https://alabamaworks.workforce.alabama.gov/vosnet/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Alabama job bank",
          "url": "https://alabamaworks.workforce.alabama.gov/vosnet/Default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "alaska-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "AK",
      "title": "Jobs in Alaska",
      "summary": "Alaska's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Alaska's job bank",
          "text": "Alaska's official job bank, as listed by CareerOneStop. Search jobs posted in Alaska.",
          "link": {
            "title": "Alaska job bank",
            "url": "https://alaskajobs.alaska.gov/vosnet/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Alaska job bank",
          "url": "https://alaskajobs.alaska.gov/vosnet/Default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "arizona-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "AZ",
      "title": "Jobs in Arizona",
      "summary": "Arizona's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Arizona's job bank",
          "text": "Arizona's official job bank, as listed by CareerOneStop. Search jobs posted in Arizona.",
          "link": {
            "title": "Arizona job bank",
            "url": "https://www.azjobconnection.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Arizona job bank",
          "url": "https://www.azjobconnection.gov/"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "arkansas-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "AR",
      "title": "Jobs in Arkansas",
      "summary": "Arkansas's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Arkansas's job bank",
          "text": "Arkansas's official job bank, as listed by CareerOneStop. Search jobs posted in Arkansas.",
          "link": {
            "title": "Arkansas job bank",
            "url": "https://www.arjoblink.arkansas.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Arkansas job bank",
          "url": "https://www.arjoblink.arkansas.gov/"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "california-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "CA",
      "title": "Jobs in California",
      "summary": "California's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "California's job bank",
          "text": "California's official job bank, as listed by CareerOneStop. Search jobs posted in California.",
          "link": {
            "title": "California job bank",
            "url": "https://www.caljobs.ca.gov/vosnet/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "California job bank",
          "url": "https://www.caljobs.ca.gov/vosnet/Default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "colorado-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "CO",
      "title": "Jobs in Colorado",
      "summary": "Colorado's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Colorado's job bank",
          "text": "Colorado's official job bank, as listed by CareerOneStop. Search jobs posted in Colorado.",
          "link": {
            "title": "Colorado job bank",
            "url": "https://myservices.connectingcolorado.gov/oneflow/rsitehome.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Colorado job bank",
          "url": "https://myservices.connectingcolorado.gov/oneflow/rsitehome.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "connecticut-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "CT",
      "title": "Jobs in Connecticut",
      "summary": "Connecticut's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Connecticut's job bank",
          "text": "Connecticut's official job bank, as listed by CareerOneStop. Search jobs posted in Connecticut.",
          "link": {
            "title": "Connecticut job bank",
            "url": "https://www.cthires.com/vosnet/default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Connecticut job bank",
          "url": "https://www.cthires.com/vosnet/default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "delaware-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "DE",
      "title": "Jobs in Delaware",
      "summary": "Delaware's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Delaware's job bank",
          "text": "Delaware's official job bank, as listed by CareerOneStop. Search jobs posted in Delaware.",
          "link": {
            "title": "Delaware job bank",
            "url": "https://joblink.delaware.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Delaware job bank",
          "url": "https://joblink.delaware.gov/"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "district-of-columbia-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "DC",
      "title": "Jobs in the District of Columbia",
      "summary": "The District of Columbia's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "The District of Columbia's job bank",
          "text": "The District of Columbia's official job bank, as listed by CareerOneStop. Search jobs posted in the District of Columbia.",
          "link": {
            "title": "The District of Columbia job bank",
            "url": "https://www.dcnetworks.org/vosnet/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "The District of Columbia job bank",
          "url": "https://www.dcnetworks.org/vosnet/Default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "georgia-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "GA",
      "title": "Jobs in Georgia",
      "summary": "Georgia's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Georgia's job bank",
          "text": "Georgia's official job bank, as listed by CareerOneStop. Search jobs posted in Georgia.",
          "link": {
            "title": "Georgia job bank",
            "url": "https://www.worksourcegaportal.com/vosnet/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Georgia job bank",
          "url": "https://www.worksourcegaportal.com/vosnet/Default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "hawaii-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "HI",
      "title": "Jobs in Hawaii",
      "summary": "Hawaii's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Hawaii's job bank",
          "text": "Hawaii's official job bank, as listed by CareerOneStop. Search jobs posted in Hawaii.",
          "link": {
            "title": "Hawaii job bank",
            "url": "https://www.hirenethawaii.com/vosnet/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Hawaii job bank",
          "url": "https://www.hirenethawaii.com/vosnet/Default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "idaho-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "ID",
      "title": "Jobs in Idaho",
      "summary": "Idaho's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Idaho's job bank",
          "text": "Idaho's official job bank, as listed by CareerOneStop. Search jobs posted in Idaho.",
          "link": {
            "title": "Idaho job bank",
            "url": "https://idahoworks.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Idaho job bank",
          "url": "https://idahoworks.gov/"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "illinois-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "IL",
      "title": "Jobs in Illinois",
      "summary": "Illinois's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Illinois's job bank",
          "text": "Illinois's official job bank, as listed by CareerOneStop. Search jobs posted in Illinois.",
          "link": {
            "title": "Illinois job bank",
            "url": "https://illinoisjoblink.illinois.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Illinois job bank",
          "url": "https://illinoisjoblink.illinois.gov/"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "indiana-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "IN",
      "title": "Jobs in Indiana",
      "summary": "Indiana's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Indiana's job bank",
          "text": "Indiana's official job bank, as listed by CareerOneStop. Search jobs posted in Indiana.",
          "link": {
            "title": "Indiana job bank",
            "url": "https://www.indianacareerconnect.com/vosnet/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Indiana job bank",
          "url": "https://www.indianacareerconnect.com/vosnet/Default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "iowa-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "IA",
      "title": "Jobs in Iowa",
      "summary": "Iowa's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Iowa's job bank",
          "text": "Iowa's official job bank, as listed by CareerOneStop. Search jobs posted in Iowa.",
          "link": {
            "title": "Iowa job bank",
            "url": "https://www.iowaworks.gov/vosnet/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Iowa job bank",
          "url": "https://www.iowaworks.gov/vosnet/Default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "kansas-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "KS",
      "title": "Jobs in Kansas",
      "summary": "Kansas's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Kansas's job bank",
          "text": "Kansas's official job bank, as listed by CareerOneStop. Search jobs posted in Kansas.",
          "link": {
            "title": "Kansas job bank",
            "url": "https://www.kansasworks.com/"
          }
        }
      ],
      "sources": [
        {
          "title": "Kansas job bank",
          "url": "https://www.kansasworks.com/"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "kentucky-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "KY",
      "title": "Jobs in Kentucky",
      "summary": "Kentucky's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Kentucky's job bank",
          "text": "Kentucky's official job bank, as listed by CareerOneStop. Search jobs posted in Kentucky.",
          "link": {
            "title": "Kentucky job bank",
            "url": "https://kyjobs.usnlx.com/jobs/"
          }
        }
      ],
      "sources": [
        {
          "title": "Kentucky job bank",
          "url": "https://kyjobs.usnlx.com/jobs/"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "louisiana-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "LA",
      "title": "Jobs in Louisiana",
      "summary": "Louisiana's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Louisiana's job bank",
          "text": "Louisiana's official job bank, as listed by CareerOneStop. Search jobs posted in Louisiana.",
          "link": {
            "title": "Louisiana job bank",
            "url": "https://www.louisianaworks.net/hire/vosnet/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Louisiana job bank",
          "url": "https://www.louisianaworks.net/hire/vosnet/Default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "maine-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "ME",
      "title": "Jobs in Maine",
      "summary": "Maine's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Maine's job bank",
          "text": "Maine's official job bank, as listed by CareerOneStop. Search jobs posted in Maine.",
          "link": {
            "title": "Maine job bank",
            "url": "https://joblink.maine.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Maine job bank",
          "url": "https://joblink.maine.gov/"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "maryland-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "MD",
      "title": "Jobs in Maryland",
      "summary": "Maryland's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Maryland's job bank",
          "text": "Maryland's official job bank, as listed by CareerOneStop. Search jobs posted in Maryland.",
          "link": {
            "title": "Maryland job bank",
            "url": "https://mwejobs.maryland.gov/vosnet/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Maryland job bank",
          "url": "https://mwejobs.maryland.gov/vosnet/Default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "massachusetts-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "MA",
      "title": "Jobs in Massachusetts",
      "summary": "Massachusetts's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Massachusetts's job bank",
          "text": "Massachusetts's official job bank, as listed by CareerOneStop. Search jobs posted in Massachusetts.",
          "link": {
            "title": "Massachusetts job bank",
            "url": "https://jobquest.mass.gov/jobquest/LandingPage.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Massachusetts job bank",
          "url": "https://jobquest.mass.gov/jobquest/LandingPage.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "michigan-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "MI",
      "title": "Jobs in Michigan",
      "summary": "Michigan's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Michigan's job bank",
          "text": "Michigan's official job bank, as listed by CareerOneStop. Search jobs posted in Michigan.",
          "link": {
            "title": "Michigan job bank",
            "url": "https://www.mitalent.org/"
          }
        }
      ],
      "sources": [
        {
          "title": "Michigan job bank",
          "url": "https://www.mitalent.org/"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "minnesota-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "MN",
      "title": "Jobs in Minnesota",
      "summary": "Minnesota's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Minnesota's job bank",
          "text": "Minnesota's official job bank, as listed by CareerOneStop. Search jobs posted in Minnesota.",
          "link": {
            "title": "Minnesota job bank",
            "url": "https://careerforce.mn.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Minnesota job bank",
          "url": "https://careerforce.mn.gov/"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "mississippi-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "MS",
      "title": "Jobs in Mississippi",
      "summary": "Mississippi's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Mississippi's job bank",
          "text": "Mississippi's official job bank, as listed by CareerOneStop. Search jobs posted in Mississippi.",
          "link": {
            "title": "Mississippi job bank",
            "url": "https://wings.mdes.ms.gov/wings/welcome.jsp"
          }
        }
      ],
      "sources": [
        {
          "title": "Mississippi job bank",
          "url": "https://wings.mdes.ms.gov/wings/welcome.jsp"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "missouri-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "MO",
      "title": "Jobs in Missouri",
      "summary": "Missouri's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Missouri's job bank",
          "text": "Missouri's official job bank, as listed by CareerOneStop. Search jobs posted in Missouri.",
          "link": {
            "title": "Missouri job bank",
            "url": "https://jobs.mo.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Missouri job bank",
          "url": "https://jobs.mo.gov/"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "montana-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "MT",
      "title": "Jobs in Montana",
      "summary": "Montana's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Montana's job bank",
          "text": "Montana's official job bank, as listed by CareerOneStop. Search jobs posted in Montana.",
          "link": {
            "title": "Montana job bank",
            "url": "https://montanaworks.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Montana job bank",
          "url": "https://montanaworks.gov/"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "nebraska-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "NE",
      "title": "Jobs in Nebraska",
      "summary": "Nebraska's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Nebraska's job bank",
          "text": "Nebraska's official job bank, as listed by CareerOneStop. Search jobs posted in Nebraska.",
          "link": {
            "title": "Nebraska job bank",
            "url": "https://neworks.nebraska.gov/vosnet/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Nebraska job bank",
          "url": "https://neworks.nebraska.gov/vosnet/Default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "nevada-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "NV",
      "title": "Jobs in Nevada",
      "summary": "Nevada's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Nevada's job bank",
          "text": "Nevada's official job bank, as listed by CareerOneStop. Search jobs posted in Nevada.",
          "link": {
            "title": "Nevada job bank",
            "url": "https://www.employnv.gov/vosnet/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Nevada job bank",
          "url": "https://www.employnv.gov/vosnet/Default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "new-hampshire-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "NH",
      "title": "Jobs in New Hampshire",
      "summary": "New Hampshire's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "New Hampshire's job bank",
          "text": "New Hampshire's official job bank, as listed by CareerOneStop. Search jobs posted in New Hampshire.",
          "link": {
            "title": "New Hampshire job bank",
            "url": "https://nhworksjobmatch.nhes.nh.gov/vosnet/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "New Hampshire job bank",
          "url": "https://nhworksjobmatch.nhes.nh.gov/vosnet/Default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "new-jersey-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "NJ",
      "title": "Jobs in New Jersey",
      "summary": "New Jersey's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "New Jersey's job bank",
          "text": "New Jersey's official job bank, as listed by CareerOneStop. Search jobs posted in New Jersey.",
          "link": {
            "title": "New Jersey job bank",
            "url": "https://nj.gov/labor/career-services/"
          }
        }
      ],
      "sources": [
        {
          "title": "New Jersey job bank",
          "url": "https://nj.gov/labor/career-services/"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "new-mexico-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "NM",
      "title": "Jobs in New Mexico",
      "summary": "New Mexico's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "New Mexico's job bank",
          "text": "New Mexico's official job bank, as listed by CareerOneStop. Search jobs posted in New Mexico.",
          "link": {
            "title": "New Mexico job bank",
            "url": "https://www.jobs.dws.nm.gov/vosnet/default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "New Mexico job bank",
          "url": "https://www.jobs.dws.nm.gov/vosnet/default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "new-york-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "NY",
      "title": "Jobs in New York",
      "summary": "New York's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "New York's job bank",
          "text": "New York's official job bank, as listed by CareerOneStop. Search jobs posted in New York.",
          "link": {
            "title": "New York job bank",
            "url": "https://newyork.usnlx.com/index.asp"
          }
        }
      ],
      "sources": [
        {
          "title": "New York job bank",
          "url": "https://newyork.usnlx.com/index.asp"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "north-carolina-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "NC",
      "title": "Jobs in North Carolina",
      "summary": "North Carolina's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "North Carolina's job bank",
          "text": "North Carolina's official job bank, as listed by CareerOneStop. Search jobs posted in North Carolina.",
          "link": {
            "title": "North Carolina job bank",
            "url": "https://www.ncworks.gov/vosnet/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "North Carolina job bank",
          "url": "https://www.ncworks.gov/vosnet/Default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "north-dakota-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "ND",
      "title": "Jobs in North Dakota",
      "summary": "North Dakota's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "North Dakota's job bank",
          "text": "North Dakota's official job bank, as listed by CareerOneStop. Search jobs posted in North Dakota.",
          "link": {
            "title": "North Dakota job bank",
            "url": "https://www.ndworkforceconnection.com/vosnet/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "North Dakota job bank",
          "url": "https://www.ndworkforceconnection.com/vosnet/Default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "ohio-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "OH",
      "title": "Jobs in Ohio",
      "summary": "Ohio's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Ohio's job bank",
          "text": "Ohio's official job bank, as listed by CareerOneStop. Search jobs posted in Ohio.",
          "link": {
            "title": "Ohio job bank",
            "url": "https://ohiomeansjobs.ohio.gov/home"
          }
        }
      ],
      "sources": [
        {
          "title": "Ohio job bank",
          "url": "https://ohiomeansjobs.ohio.gov/home"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "oklahoma-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "OK",
      "title": "Jobs in Oklahoma",
      "summary": "Oklahoma's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Oklahoma's job bank",
          "text": "Oklahoma's official job bank, as listed by CareerOneStop. Search jobs posted in Oklahoma.",
          "link": {
            "title": "Oklahoma job bank",
            "url": "https://www.employoklahoma.gov/Participants/s/"
          }
        }
      ],
      "sources": [
        {
          "title": "Oklahoma job bank",
          "url": "https://www.employoklahoma.gov/Participants/s/"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "oregon-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "OR",
      "title": "Jobs in Oregon",
      "summary": "Oregon's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Oregon's job bank",
          "text": "Oregon's official job bank, as listed by CareerOneStop. Search jobs posted in Oregon.",
          "link": {
            "title": "Oregon job bank",
            "url": "https://secure.emp.state.or.us/jobs/index.cfm?bkmk=w9"
          }
        }
      ],
      "sources": [
        {
          "title": "Oregon job bank",
          "url": "https://secure.emp.state.or.us/jobs/index.cfm?bkmk=w9"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "pennsylvania-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "PA",
      "title": "Jobs in Pennsylvania",
      "summary": "Pennsylvania's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Pennsylvania's job bank",
          "text": "Pennsylvania's official job bank, as listed by CareerOneStop. Search jobs posted in Pennsylvania.",
          "link": {
            "title": "Pennsylvania job bank",
            "url": "https://www.pacareerlink.pa.gov/jponline/Common/LandingPage/"
          }
        }
      ],
      "sources": [
        {
          "title": "Pennsylvania job bank",
          "url": "https://www.pacareerlink.pa.gov/jponline/Common/LandingPage/"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "rhode-island-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "RI",
      "title": "Jobs in Rhode Island",
      "summary": "Rhode Island's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Rhode Island's job bank",
          "text": "Rhode Island's official job bank, as listed by CareerOneStop. Search jobs posted in Rhode Island.",
          "link": {
            "title": "Rhode Island job bank",
            "url": "https://www.employri.org/vosnet/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Rhode Island job bank",
          "url": "https://www.employri.org/vosnet/Default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "south-carolina-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "SC",
      "title": "Jobs in South Carolina",
      "summary": "South Carolina's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "South Carolina's job bank",
          "text": "South Carolina's official job bank, as listed by CareerOneStop. Search jobs posted in South Carolina.",
          "link": {
            "title": "South Carolina job bank",
            "url": "https://jobs.scworks.org/vosnet/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "South Carolina job bank",
          "url": "https://jobs.scworks.org/vosnet/Default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "south-dakota-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "SD",
      "title": "Jobs in South Dakota",
      "summary": "South Dakota's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "South Dakota's job bank",
          "text": "South Dakota's official job bank, as listed by CareerOneStop. Search jobs posted in South Dakota.",
          "link": {
            "title": "South Dakota job bank",
            "url": "https://www.southdakotaworks.org/vosnet/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "South Dakota job bank",
          "url": "https://www.southdakotaworks.org/vosnet/Default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "tennessee-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "TN",
      "title": "Jobs in Tennessee",
      "summary": "Tennessee's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Tennessee's job bank",
          "text": "Tennessee's official job bank, as listed by CareerOneStop. Search jobs posted in Tennessee.",
          "link": {
            "title": "Tennessee job bank",
            "url": "https://www.tn.gov/jobs4tn"
          }
        }
      ],
      "sources": [
        {
          "title": "Tennessee job bank",
          "url": "https://www.tn.gov/jobs4tn"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "texas-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "TX",
      "title": "Jobs in Texas",
      "summary": "Texas's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Texas's job bank",
          "text": "Texas's official job bank, as listed by CareerOneStop. Search jobs posted in Texas.",
          "link": {
            "title": "Texas job bank",
            "url": "https://www.workintexas.com/vosnet/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Texas job bank",
          "url": "https://www.workintexas.com/vosnet/Default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "utah-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "UT",
      "title": "Jobs in Utah",
      "summary": "Utah's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Utah's job bank",
          "text": "Utah's official job bank, as listed by CareerOneStop. Search jobs posted in Utah.",
          "link": {
            "title": "Utah job bank",
            "url": "https://jobs.utah.gov/index.html"
          }
        }
      ],
      "sources": [
        {
          "title": "Utah job bank",
          "url": "https://jobs.utah.gov/index.html"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "vermont-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "VT",
      "title": "Jobs in Vermont",
      "summary": "Vermont's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Vermont's job bank",
          "text": "Vermont's official job bank, as listed by CareerOneStop. Search jobs posted in Vermont.",
          "link": {
            "title": "Vermont job bank",
            "url": "https://www.vermontjoblink.com/"
          }
        }
      ],
      "sources": [
        {
          "title": "Vermont job bank",
          "url": "https://www.vermontjoblink.com/"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "virginia-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "VA",
      "title": "Jobs in Virginia",
      "summary": "Virginia's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Virginia's job bank",
          "text": "Virginia's official job bank, as listed by CareerOneStop. Search jobs posted in Virginia.",
          "link": {
            "title": "Virginia job bank",
            "url": "https://vawc.virginia.gov/vosnet/Default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Virginia job bank",
          "url": "https://vawc.virginia.gov/vosnet/Default.aspx"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "washington-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "WA",
      "title": "Jobs in Washington",
      "summary": "Washington's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Washington's job bank",
          "text": "Washington's official job bank, as listed by CareerOneStop. Search jobs posted in Washington.",
          "link": {
            "title": "Washington job bank",
            "url": "https://worksource.my.site.com/worksourcewa/"
          }
        }
      ],
      "sources": [
        {
          "title": "Washington job bank",
          "url": "https://worksource.my.site.com/worksourcewa/"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "west-virginia-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "WV",
      "title": "Jobs in West Virginia",
      "summary": "West Virginia's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "West Virginia's job bank",
          "text": "West Virginia's official job bank, as listed by CareerOneStop. Search jobs posted in West Virginia.",
          "link": {
            "title": "West Virginia job bank",
            "url": "https://workforcewv.org/job-seeker/"
          }
        }
      ],
      "sources": [
        {
          "title": "West Virginia job bank",
          "url": "https://workforcewv.org/job-seeker/"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "wisconsin-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "WI",
      "title": "Jobs in Wisconsin",
      "summary": "Wisconsin's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Wisconsin's job bank",
          "text": "Wisconsin's official job bank, as listed by CareerOneStop. Search jobs posted in Wisconsin.",
          "link": {
            "title": "Wisconsin job bank",
            "url": "https://jobcenterofwisconsin.com/"
          }
        }
      ],
      "sources": [
        {
          "title": "Wisconsin job bank",
          "url": "https://jobcenterofwisconsin.com/"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "wyoming-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "WY",
      "title": "Jobs in Wyoming",
      "summary": "Wyoming's official job bank.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-job-bank",
          "title": "Wyoming's job bank",
          "text": "Wyoming's official job bank, as listed by CareerOneStop. Search jobs posted in Wyoming.",
          "link": {
            "title": "Wyoming job bank",
            "url": "https://hire.wyo.gov/home"
          }
        }
      ],
      "sources": [
        {
          "title": "Wyoming job bank",
          "url": "https://hire.wyo.gov/home"
        },
        {
          "title": "CareerOneStop: State Job Banks",
          "url": "https://www.careeronestop.org/JobSearch/FindJobs/state-job-banks.aspx"
        }
      ]
    },
    {
      "key": "entrance-tests",
      "revision": 1,
      "topic": "school",
      "region": "US",
      "title": "Tests to get in",
      "summary": "Each school says which tests it wants, and many colleges don't require the SAT or ACT. Check the school's own admission page first.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "ged",
          "title": "The GED test",
          "text": "If you didn't finish high school, the GED earns a high school equivalency diploma. It has four subjects (math, science, social studies, and reasoning through language arts) that you can take together or one at a time at an official test center. A free account on the official site has study help and lets you schedule.",
          "link": {
            "title": "GED: the official site of the GED test",
            "url": "https://www.ged.com/"
          },
          "fallback": "If the link doesn't open, search for the official GED site, ged.com."
        },
        {
          "id": "sat",
          "title": "The SAT",
          "text": "A college admissions test from College Board. Eligible students can take it with a fee waiver; the SAT site explains who qualifies.",
          "link": {
            "title": "College Board: The SAT",
            "url": "https://satsuite.collegeboard.org/sat"
          },
          "fallback": "If the link doesn't open, go to collegeboard.org and choose the SAT."
        },
        {
          "id": "act",
          "title": "The ACT",
          "text": "A college admissions test in English, math and reading, with optional science and writing. ACT has a fee waiver program based on where you live and your household income.",
          "link": {
            "title": "ACT: The ACT test for students",
            "url": "https://www.act.org/content/act/en/products-and-services/the-act.html"
          },
          "fallback": "If the link doesn't open, go to act.org and choose The ACT."
        },
        {
          "id": "accuplacer",
          "title": "ACCUPLACER placement tests",
          "text": "Some colleges use ACCUPLACER to place you in the right first courses, for example in math or writing. Ask your college whether you need it; the official site has practice.",
          "link": {
            "title": "College Board: ACCUPLACER for students",
            "url": "https://accuplacer.collegeboard.org/students"
          },
          "fallback": "If the link doesn't open, go to collegeboard.org and search for ACCUPLACER."
        },
        {
          "id": "health-program-tests",
          "title": "Nursing and health program tests",
          "text": "Some nursing and health programs ask for an entrance test, such as the ATI TEAS, which you can take at a school, a testing center or online with a remote proctor. Your program tells you which test it wants and the score it needs.",
          "link": {
            "title": "ATI: the ATI TEAS exam",
            "url": "https://www.atitesting.com/teas"
          },
          "fallback": "If the link doesn't open, ask the program's admissions office which entrance test it uses."
        }
      ],
      "sources": [
        {
          "title": "GED: the official site of the GED test",
          "url": "https://www.ged.com/"
        },
        {
          "title": "College Board: The SAT",
          "url": "https://satsuite.collegeboard.org/sat"
        },
        {
          "title": "ACT: The ACT test for students",
          "url": "https://www.act.org/content/act/en/products-and-services/the-act.html"
        },
        {
          "title": "College Board: ACCUPLACER for students",
          "url": "https://accuplacer.collegeboard.org/students"
        },
        {
          "title": "ATI: the ATI TEAS exam",
          "url": "https://www.atitesting.com/teas"
        }
      ]
    },
    {
      "key": "florida-school",
      "revision": 1,
      "topic": "school",
      "region": "FL",
      "title": "Finishing high school as an adult in Florida",
      "summary": "Florida's free and low-cost adult education programs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "florida-adult-education",
          "title": "Adult education in Florida",
          "text": "Florida's adult education programs are for people 16 or older who are not in school and don't have a high school diploma. They include GED preparation, and adult learners can earn a high school diploma or its equivalent by passing the GED tests.",
          "link": {
            "title": "Florida Department of Education: Adult Education",
            "url": "https://www.fldoe.org/academics/career-adult-edu/adult-edu/"
          },
          "fallback": "If the link doesn't open, go to fldoe.org and search for Adult Education."
        }
      ],
      "sources": [
        {
          "title": "Florida Department of Education: Adult Education",
          "url": "https://www.fldoe.org/academics/career-adult-edu/adult-edu/"
        }
      ]
    },
    {
      "key": "alabama-school",
      "revision": 1,
      "topic": "school",
      "region": "AL",
      "title": "Finishing high school as an adult in Alabama",
      "summary": "Who runs adult education in Alabama.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Alabama",
          "text": "The Alabama Community College System runs adult education in Alabama, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "The Alabama Community College System",
            "url": "https://www.accs.edu/adult-education/ged/"
          }
        }
      ],
      "sources": [
        {
          "title": "The Alabama Community College System",
          "url": "https://www.accs.edu/adult-education/ged/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Alabama",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/al"
        }
      ]
    },
    {
      "key": "alaska-school",
      "revision": 1,
      "topic": "school",
      "region": "AK",
      "title": "Finishing high school as an adult in Alaska",
      "summary": "Who runs adult education in Alaska.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Alaska",
          "text": "Department of Labor & Workforce Development — Alaska Adult Education/ GED Office runs adult education in Alaska, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Department of Labor & Workforce Development — Alaska Adult Education/ GED Office",
            "url": "https://jobs.alaska.gov/aae/"
          }
        }
      ],
      "sources": [
        {
          "title": "Department of Labor & Workforce Development — Alaska Adult Education/ GED Office",
          "url": "https://jobs.alaska.gov/aae/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Alaska",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ak"
        }
      ]
    },
    {
      "key": "arizona-school",
      "revision": 1,
      "topic": "school",
      "region": "AZ",
      "title": "Finishing high school as an adult in Arizona",
      "summary": "Who runs adult education in Arizona.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Arizona",
          "text": "The U.S. Department of Education's contacts page for Arizona lists its adult education office, which runs classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "U.S. Department of Education: State Contacts for Arizona",
            "url": "https://www.ed.gov/about/contact-us/state-contacts/az"
          }
        }
      ],
      "sources": [
        {
          "title": "U.S. Department of Education: State Contacts for Arizona",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/az"
        }
      ]
    },
    {
      "key": "arkansas-school",
      "revision": 1,
      "topic": "school",
      "region": "AR",
      "title": "Finishing high school as an adult in Arkansas",
      "summary": "Who runs adult education in Arkansas.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Arkansas",
          "text": "Arkansas Division of Workforce Services — Adult Education runs adult education in Arkansas, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Arkansas Division of Workforce Services — Adult Education",
            "url": "https://dws.arkansas.gov/adult-education/"
          }
        }
      ],
      "sources": [
        {
          "title": "Arkansas Division of Workforce Services — Adult Education",
          "url": "https://dws.arkansas.gov/adult-education/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Arkansas",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ar"
        }
      ]
    },
    {
      "key": "california-school",
      "revision": 1,
      "topic": "school",
      "region": "CA",
      "title": "Finishing high school as an adult in California",
      "summary": "Who runs adult education in California.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in California",
          "text": "Adult Education — Career and College Transition Division runs adult education in California, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Adult Education — Career and College Transition Division",
            "url": "https://www.cde.ca.gov/re/di/or/scald.asp"
          }
        }
      ],
      "sources": [
        {
          "title": "Adult Education — Career and College Transition Division",
          "url": "https://www.cde.ca.gov/re/di/or/scald.asp"
        },
        {
          "title": "U.S. Department of Education: State Contacts for California",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ca"
        }
      ]
    },
    {
      "key": "colorado-school",
      "revision": 1,
      "topic": "school",
      "region": "CO",
      "title": "Finishing high school as an adult in Colorado",
      "summary": "Who runs adult education in Colorado.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Colorado",
          "text": "The U.S. Department of Education's contacts page for Colorado lists its adult education office, which runs classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "U.S. Department of Education: State Contacts for Colorado",
            "url": "https://www.ed.gov/about/contact-us/state-contacts/co"
          }
        }
      ],
      "sources": [
        {
          "title": "U.S. Department of Education: State Contacts for Colorado",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/co"
        }
      ]
    },
    {
      "key": "connecticut-school",
      "revision": 1,
      "topic": "school",
      "region": "CT",
      "title": "Finishing high school as an adult in Connecticut",
      "summary": "Who runs adult education in Connecticut.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Connecticut",
          "text": "Adult Education runs adult education in Connecticut, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Adult Education",
            "url": "https://portal.ct.gov/SDE/Services/Adult-Education"
          }
        }
      ],
      "sources": [
        {
          "title": "Adult Education",
          "url": "https://portal.ct.gov/SDE/Services/Adult-Education"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Connecticut",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ct"
        }
      ]
    },
    {
      "key": "delaware-school",
      "revision": 1,
      "topic": "school",
      "region": "DE",
      "title": "Finishing high school as an adult in Delaware",
      "summary": "Who runs adult education in Delaware.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Delaware",
          "text": "Adult and Prison Education Resources — Delaware Department of Education runs adult education in Delaware, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Adult and Prison Education Resources — Delaware Department of Education",
            "url": "https://education.delaware.gov/families/college-career-life/adult-education/"
          }
        }
      ],
      "sources": [
        {
          "title": "Adult and Prison Education Resources — Delaware Department of Education",
          "url": "https://education.delaware.gov/families/college-career-life/adult-education/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Delaware",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/de"
        }
      ]
    },
    {
      "key": "district-of-columbia-school",
      "revision": 1,
      "topic": "school",
      "region": "DC",
      "title": "Finishing high school as an adult in the District of Columbia",
      "summary": "Who runs adult education in the District of Columbia.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in the District of Columbia",
          "text": "Adult and Family Education — Office of the State Superintendent of Education runs adult education in the District of Columbia, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Adult and Family Education — Office of the State Superintendent of Education",
            "url": "https://osse.dc.gov/service/adult-education-and-training"
          }
        }
      ],
      "sources": [
        {
          "title": "Adult and Family Education — Office of the State Superintendent of Education",
          "url": "https://osse.dc.gov/service/adult-education-and-training"
        },
        {
          "title": "U.S. Department of Education: State Contacts for District of Columbia",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/dc"
        }
      ]
    },
    {
      "key": "georgia-school",
      "revision": 1,
      "topic": "school",
      "region": "GA",
      "title": "Finishing high school as an adult in Georgia",
      "summary": "Who runs adult education in Georgia.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Georgia",
          "text": "Technical College System Of Georgia — Adult Education Programs runs adult education in Georgia, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Technical College System Of Georgia — Adult Education Programs",
            "url": "https://www.tcsg.edu/adult-education/"
          }
        }
      ],
      "sources": [
        {
          "title": "Technical College System Of Georgia — Adult Education Programs",
          "url": "https://www.tcsg.edu/adult-education/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Georgia",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ga"
        }
      ]
    },
    {
      "key": "hawaii-school",
      "revision": 1,
      "topic": "school",
      "region": "HI",
      "title": "Finishing high school as an adult in Hawaii",
      "summary": "Who runs adult education in Hawaii.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Hawaii",
          "text": "The U.S. Department of Education's contacts page for Hawaii lists its adult education office, which runs classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "U.S. Department of Education: State Contacts for Hawaii",
            "url": "https://www.ed.gov/about/contact-us/state-contacts/hi"
          }
        }
      ],
      "sources": [
        {
          "title": "U.S. Department of Education: State Contacts for Hawaii",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/hi"
        }
      ]
    },
    {
      "key": "idaho-school",
      "revision": 1,
      "topic": "school",
      "region": "ID",
      "title": "Finishing high school as an adult in Idaho",
      "summary": "Who runs adult education in Idaho.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Idaho",
          "text": "Adult Education Office — Idaho Career and Technical Education runs adult education in Idaho, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Adult Education Office — Idaho Career and Technical Education",
            "url": "https://cte.idaho.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Adult Education Office — Idaho Career and Technical Education",
          "url": "https://cte.idaho.gov/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Idaho",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/id"
        }
      ]
    },
    {
      "key": "illinois-school",
      "revision": 1,
      "topic": "school",
      "region": "IL",
      "title": "Finishing high school as an adult in Illinois",
      "summary": "Who runs adult education in Illinois.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Illinois",
          "text": "Illinois Community College Board — Adult Education and Family Literacy runs adult education in Illinois, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Illinois Community College Board — Adult Education and Family Literacy",
            "url": "https://www.iccb.org/divisions/adult-education/"
          }
        }
      ],
      "sources": [
        {
          "title": "Illinois Community College Board — Adult Education and Family Literacy",
          "url": "https://www.iccb.org/divisions/adult-education/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Illinois",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/il"
        }
      ]
    },
    {
      "key": "indiana-school",
      "revision": 1,
      "topic": "school",
      "region": "IN",
      "title": "Finishing high school as an adult in Indiana",
      "summary": "Who runs adult education in Indiana.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Indiana",
          "text": "Department of Workforce Development runs adult education in Indiana, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Department of Workforce Development",
            "url": "https://www.in.gov/dwd/career-training-adult-ed/adult-ed/"
          }
        }
      ],
      "sources": [
        {
          "title": "Department of Workforce Development",
          "url": "https://www.in.gov/dwd/career-training-adult-ed/adult-ed/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Indiana",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/in"
        }
      ]
    },
    {
      "key": "iowa-school",
      "revision": 1,
      "topic": "school",
      "region": "IA",
      "title": "Finishing high school as an adult in Iowa",
      "summary": "Who runs adult education in Iowa.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Iowa",
          "text": "Iowa Workforce Development — Adult Education and Literacy Programs runs adult education in Iowa, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Iowa Workforce Development — Adult Education and Literacy Programs",
            "url": "https://educate.iowa.gov/higher-ed/hsed"
          }
        }
      ],
      "sources": [
        {
          "title": "Iowa Workforce Development — Adult Education and Literacy Programs",
          "url": "https://educate.iowa.gov/higher-ed/hsed"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Iowa",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ia"
        }
      ]
    },
    {
      "key": "kansas-school",
      "revision": 1,
      "topic": "school",
      "region": "KS",
      "title": "Finishing high school as an adult in Kansas",
      "summary": "Who runs adult education in Kansas.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Kansas",
          "text": "Kansas Board of Regents runs adult education in Kansas, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Kansas Board of Regents",
            "url": "https://kansasregents.gov/workforce_development/adult-education"
          }
        }
      ],
      "sources": [
        {
          "title": "Kansas Board of Regents",
          "url": "https://kansasregents.gov/workforce_development/adult-education"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Kansas",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ks"
        }
      ]
    },
    {
      "key": "kentucky-school",
      "revision": 1,
      "topic": "school",
      "region": "KY",
      "title": "Finishing high school as an adult in Kentucky",
      "summary": "Who runs adult education in Kentucky.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Kentucky",
          "text": "Kentucky Adult Education Skills — Council on Postsecondary Education runs adult education in Kentucky, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Kentucky Adult Education Skills — Council on Postsecondary Education",
            "url": "https://cpe.ky.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Kentucky Adult Education Skills — Council on Postsecondary Education",
          "url": "https://cpe.ky.gov/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Kentucky",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ky"
        }
      ]
    },
    {
      "key": "louisiana-school",
      "revision": 1,
      "topic": "school",
      "region": "LA",
      "title": "Finishing high school as an adult in Louisiana",
      "summary": "Who runs adult education in Louisiana.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Louisiana",
          "text": "The U.S. Department of Education's contacts page for Louisiana lists its adult education office, which runs classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "U.S. Department of Education: State Contacts for Louisiana",
            "url": "https://www.ed.gov/about/contact-us/state-contacts/la"
          }
        }
      ],
      "sources": [
        {
          "title": "U.S. Department of Education: State Contacts for Louisiana",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/la"
        }
      ]
    },
    {
      "key": "maine-school",
      "revision": 1,
      "topic": "school",
      "region": "ME",
      "title": "Finishing high school as an adult in Maine",
      "summary": "Who runs adult education in Maine.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Maine",
          "text": "The U.S. Department of Education's contacts page for Maine lists its adult education office, which runs classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "U.S. Department of Education: State Contacts for Maine",
            "url": "https://www.ed.gov/about/contact-us/state-contacts/me"
          }
        }
      ],
      "sources": [
        {
          "title": "U.S. Department of Education: State Contacts for Maine",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/me"
        }
      ]
    },
    {
      "key": "maryland-school",
      "revision": 1,
      "topic": "school",
      "region": "MD",
      "title": "Finishing high school as an adult in Maryland",
      "summary": "Who runs adult education in Maryland.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Maryland",
          "text": "Division of Workforce Development and Adult Learning — Maryland Department of Labor runs adult education in Maryland, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Division of Workforce Development and Adult Learning — Maryland Department of Labor",
            "url": "https://www.dllr.state.md.us/adultliteracy/"
          }
        }
      ],
      "sources": [
        {
          "title": "Division of Workforce Development and Adult Learning — Maryland Department of Labor",
          "url": "https://www.dllr.state.md.us/adultliteracy/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Maryland",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/md"
        }
      ]
    },
    {
      "key": "massachusetts-school",
      "revision": 1,
      "topic": "school",
      "region": "MA",
      "title": "Finishing high school as an adult in Massachusetts",
      "summary": "Who runs adult education in Massachusetts.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Massachusetts",
          "text": "Massachusetts adult education runs adult education in Massachusetts, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Massachusetts adult education",
            "url": "https://publicadulteducation.mass.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Massachusetts adult education",
          "url": "https://publicadulteducation.mass.gov/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Massachusetts",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ma"
        }
      ]
    },
    {
      "key": "michigan-school",
      "revision": 1,
      "topic": "school",
      "region": "MI",
      "title": "Finishing high school as an adult in Michigan",
      "summary": "Who runs adult education in Michigan.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Michigan",
          "text": "The U.S. Department of Education's contacts page for Michigan lists its adult education office, which runs classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "U.S. Department of Education: State Contacts for Michigan",
            "url": "https://www.ed.gov/about/contact-us/state-contacts/mi"
          }
        }
      ],
      "sources": [
        {
          "title": "U.S. Department of Education: State Contacts for Michigan",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/mi"
        }
      ]
    },
    {
      "key": "minnesota-school",
      "revision": 1,
      "topic": "school",
      "region": "MN",
      "title": "Finishing high school as an adult in Minnesota",
      "summary": "Who runs adult education in Minnesota.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Minnesota",
          "text": "Minnesota Department of Education runs adult education in Minnesota, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Minnesota Department of Education",
            "url": "https://mnabe.org/"
          }
        }
      ],
      "sources": [
        {
          "title": "Minnesota Department of Education",
          "url": "https://mnabe.org/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Minnesota",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/mn"
        }
      ]
    },
    {
      "key": "mississippi-school",
      "revision": 1,
      "topic": "school",
      "region": "MS",
      "title": "Finishing high school as an adult in Mississippi",
      "summary": "Who runs adult education in Mississippi.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Mississippi",
          "text": "The U.S. Department of Education's contacts page for Mississippi lists its adult education office, which runs classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "U.S. Department of Education: State Contacts for Mississippi",
            "url": "https://www.ed.gov/about/contact-us/state-contacts/ms"
          }
        }
      ],
      "sources": [
        {
          "title": "U.S. Department of Education: State Contacts for Mississippi",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ms"
        }
      ]
    },
    {
      "key": "missouri-school",
      "revision": 1,
      "topic": "school",
      "region": "MO",
      "title": "Finishing high school as an adult in Missouri",
      "summary": "Who runs adult education in Missouri.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Missouri",
          "text": "Adult Education Office — State Department of Elementary and Secondary Education runs adult education in Missouri, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Adult Education Office — State Department of Elementary and Secondary Education",
            "url": "https://dese.mo.gov/college-career-readiness/adult-education-literacy"
          }
        }
      ],
      "sources": [
        {
          "title": "Adult Education Office — State Department of Elementary and Secondary Education",
          "url": "https://dese.mo.gov/college-career-readiness/adult-education-literacy"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Missouri",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/mo"
        }
      ]
    },
    {
      "key": "montana-school",
      "revision": 1,
      "topic": "school",
      "region": "MT",
      "title": "Finishing high school as an adult in Montana",
      "summary": "Who runs adult education in Montana.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Montana",
          "text": "The U.S. Department of Education's contacts page for Montana lists its adult education office, which runs classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "U.S. Department of Education: State Contacts for Montana",
            "url": "https://www.ed.gov/about/contact-us/state-contacts/mt"
          }
        }
      ],
      "sources": [
        {
          "title": "U.S. Department of Education: State Contacts for Montana",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/mt"
        }
      ]
    },
    {
      "key": "nebraska-school",
      "revision": 1,
      "topic": "school",
      "region": "NE",
      "title": "Finishing high school as an adult in Nebraska",
      "summary": "Who runs adult education in Nebraska.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Nebraska",
          "text": "Adult Education — Nebraska Department of Education runs adult education in Nebraska, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Adult Education — Nebraska Department of Education",
            "url": "https://www.education.ne.gov/ADED/"
          }
        }
      ],
      "sources": [
        {
          "title": "Adult Education — Nebraska Department of Education",
          "url": "https://www.education.ne.gov/ADED/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Nebraska",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ne"
        }
      ]
    },
    {
      "key": "nevada-school",
      "revision": 1,
      "topic": "school",
      "region": "NV",
      "title": "Finishing high school as an adult in Nevada",
      "summary": "Who runs adult education in Nevada.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Nevada",
          "text": "Nevada Department of Education — Office of Adult Education runs adult education in Nevada, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Nevada Department of Education — Office of Adult Education",
            "url": "https://nevadaadulteducation.org/Contact-Us"
          }
        }
      ],
      "sources": [
        {
          "title": "Nevada Department of Education — Office of Adult Education",
          "url": "https://nevadaadulteducation.org/Contact-Us"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Nevada",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/nv"
        }
      ]
    },
    {
      "key": "new-hampshire-school",
      "revision": 1,
      "topic": "school",
      "region": "NH",
      "title": "Finishing high school as an adult in New Hampshire",
      "summary": "Who runs adult education in New Hampshire.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in New Hampshire",
          "text": "Bureau of Adult Education — New Hampshire Department of Education runs adult education in New Hampshire, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Bureau of Adult Education — New Hampshire Department of Education",
            "url": "https://www.education.nh.gov/who-we-are/division-of-learner-support/bureau-career-development/office-adult-education"
          }
        }
      ],
      "sources": [
        {
          "title": "Bureau of Adult Education — New Hampshire Department of Education",
          "url": "https://www.education.nh.gov/who-we-are/division-of-learner-support/bureau-career-development/office-adult-education"
        },
        {
          "title": "U.S. Department of Education: State Contacts for New Hampshire",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/nh"
        }
      ]
    },
    {
      "key": "new-jersey-school",
      "revision": 1,
      "topic": "school",
      "region": "NJ",
      "title": "Finishing high school as an adult in New Jersey",
      "summary": "Who runs adult education in New Jersey.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in New Jersey",
          "text": "The U.S. Department of Education's contacts page for New Jersey lists its adult education office, which runs classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "U.S. Department of Education: State Contacts for New Jersey",
            "url": "https://www.ed.gov/about/contact-us/state-contacts/nj"
          }
        }
      ],
      "sources": [
        {
          "title": "U.S. Department of Education: State Contacts for New Jersey",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/nj"
        }
      ]
    },
    {
      "key": "new-mexico-school",
      "revision": 1,
      "topic": "school",
      "region": "NM",
      "title": "Finishing high school as an adult in New Mexico",
      "summary": "Who runs adult education in New Mexico.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in New Mexico",
          "text": "Adult Basic Education — New Mexico Higher Education Department runs adult education in New Mexico, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Adult Basic Education — New Mexico Higher Education Department",
            "url": "https://hed.nm.gov/students-parents/adult_education"
          }
        }
      ],
      "sources": [
        {
          "title": "Adult Basic Education — New Mexico Higher Education Department",
          "url": "https://hed.nm.gov/students-parents/adult_education"
        },
        {
          "title": "U.S. Department of Education: State Contacts for New Mexico",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/nm"
        }
      ]
    },
    {
      "key": "new-york-school",
      "revision": 1,
      "topic": "school",
      "region": "NY",
      "title": "Finishing high school as an adult in New York",
      "summary": "Who runs adult education in New York.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in New York",
          "text": "Adult Education Programs and Policy (AEPP) — The New York State Education Department runs adult education in New York, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Adult Education Programs and Policy (AEPP) — The New York State Education Department",
            "url": "https://www.acces.nysed.gov/aepp/welcome-adult-education-programs-and-policy-aepp"
          }
        }
      ],
      "sources": [
        {
          "title": "Adult Education Programs and Policy (AEPP) — The New York State Education Department",
          "url": "https://www.acces.nysed.gov/aepp/welcome-adult-education-programs-and-policy-aepp"
        },
        {
          "title": "U.S. Department of Education: State Contacts for New York",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ny"
        }
      ]
    },
    {
      "key": "north-carolina-school",
      "revision": 1,
      "topic": "school",
      "region": "NC",
      "title": "Finishing high school as an adult in North Carolina",
      "summary": "Who runs adult education in North Carolina.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in North Carolina",
          "text": "The U.S. Department of Education's contacts page for North Carolina lists its adult education office, which runs classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "U.S. Department of Education: State Contacts for North Carolina",
            "url": "https://www.ed.gov/about/contact-us/state-contacts/nc"
          }
        }
      ],
      "sources": [
        {
          "title": "U.S. Department of Education: State Contacts for North Carolina",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/nc"
        }
      ]
    },
    {
      "key": "north-dakota-school",
      "revision": 1,
      "topic": "school",
      "region": "ND",
      "title": "Finishing high school as an adult in North Dakota",
      "summary": "Who runs adult education in North Dakota.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in North Dakota",
          "text": "Adult Education Unit — Department of Public Instruction runs adult education in North Dakota, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Adult Education Unit — Department of Public Instruction",
            "url": "https://www.nd.gov/dpi/education-programs/adult-education-ged"
          }
        }
      ],
      "sources": [
        {
          "title": "Adult Education Unit — Department of Public Instruction",
          "url": "https://www.nd.gov/dpi/education-programs/adult-education-ged"
        },
        {
          "title": "U.S. Department of Education: State Contacts for North Dakota",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/nd"
        }
      ]
    },
    {
      "key": "ohio-school",
      "revision": 1,
      "topic": "school",
      "region": "OH",
      "title": "Finishing high school as an adult in Ohio",
      "summary": "Who runs adult education in Ohio.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Ohio",
          "text": "The U.S. Department of Education's contacts page for Ohio lists its adult education office, which runs classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "U.S. Department of Education: State Contacts for Ohio",
            "url": "https://www.ed.gov/about/contact-us/state-contacts/oh"
          }
        }
      ],
      "sources": [
        {
          "title": "U.S. Department of Education: State Contacts for Ohio",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/oh"
        }
      ]
    },
    {
      "key": "oklahoma-school",
      "revision": 1,
      "topic": "school",
      "region": "OK",
      "title": "Finishing high school as an adult in Oklahoma",
      "summary": "Who runs adult education in Oklahoma.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Oklahoma",
          "text": "The U.S. Department of Education's contacts page for Oklahoma lists its adult education office, which runs classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "U.S. Department of Education: State Contacts for Oklahoma",
            "url": "https://www.ed.gov/about/contact-us/state-contacts/ok"
          }
        }
      ],
      "sources": [
        {
          "title": "U.S. Department of Education: State Contacts for Oklahoma",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ok"
        }
      ]
    },
    {
      "key": "oregon-school",
      "revision": 1,
      "topic": "school",
      "region": "OR",
      "title": "Finishing high school as an adult in Oregon",
      "summary": "Who runs adult education in Oregon.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Oregon",
          "text": "The U.S. Department of Education's contacts page for Oregon lists its adult education office, which runs classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "U.S. Department of Education: State Contacts for Oregon",
            "url": "https://www.ed.gov/about/contact-us/state-contacts/or"
          }
        }
      ],
      "sources": [
        {
          "title": "U.S. Department of Education: State Contacts for Oregon",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/or"
        }
      ]
    },
    {
      "key": "pennsylvania-school",
      "revision": 1,
      "topic": "school",
      "region": "PA",
      "title": "Finishing high school as an adult in Pennsylvania",
      "summary": "Who runs adult education in Pennsylvania.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Pennsylvania",
          "text": "Bureau of Postsecondary and Adult Education — Pennsylvania Department of Education runs adult education in Pennsylvania, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Bureau of Postsecondary and Adult Education — Pennsylvania Department of Education",
            "url": "https://www.pa.gov/agencies/education/programs-and-services/instruction/adult-basic-and-family-literacy-education"
          }
        }
      ],
      "sources": [
        {
          "title": "Bureau of Postsecondary and Adult Education — Pennsylvania Department of Education",
          "url": "https://www.pa.gov/agencies/education/programs-and-services/instruction/adult-basic-and-family-literacy-education"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Pennsylvania",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/pa"
        }
      ]
    },
    {
      "key": "rhode-island-school",
      "revision": 1,
      "topic": "school",
      "region": "RI",
      "title": "Finishing high school as an adult in Rhode Island",
      "summary": "Who runs adult education in Rhode Island.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Rhode Island",
          "text": "Office of College and Career Readiness — State Department of Elementary and Secondary Education runs adult education in Rhode Island, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Office of College and Career Readiness — State Department of Elementary and Secondary Education",
            "url": "https://ride.ri.gov/students-families/education-programs/adult-education-and-ged"
          }
        }
      ],
      "sources": [
        {
          "title": "Office of College and Career Readiness — State Department of Elementary and Secondary Education",
          "url": "https://ride.ri.gov/students-families/education-programs/adult-education-and-ged"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Rhode Island",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ri"
        }
      ]
    },
    {
      "key": "south-carolina-school",
      "revision": 1,
      "topic": "school",
      "region": "SC",
      "title": "Finishing high school as an adult in South Carolina",
      "summary": "Who runs adult education in South Carolina.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in South Carolina",
          "text": "Office of Adult Education runs adult education in South Carolina, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Office of Adult Education",
            "url": "https://adulted.ed.sc.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Office of Adult Education",
          "url": "https://adulted.ed.sc.gov/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for South Carolina",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/sc"
        }
      ]
    },
    {
      "key": "south-dakota-school",
      "revision": 1,
      "topic": "school",
      "region": "SD",
      "title": "Finishing high school as an adult in South Dakota",
      "summary": "Who runs adult education in South Dakota.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in South Dakota",
          "text": "South Dakota Department of Labor and Regulation runs adult education in South Dakota, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "South Dakota Department of Labor and Regulation",
            "url": "https://dlr.sd.gov/workforce_services/individuals/adult_education.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "South Dakota Department of Labor and Regulation",
          "url": "https://dlr.sd.gov/workforce_services/individuals/adult_education.aspx"
        },
        {
          "title": "U.S. Department of Education: State Contacts for South Dakota",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/sd"
        }
      ]
    },
    {
      "key": "tennessee-school",
      "revision": 1,
      "topic": "school",
      "region": "TN",
      "title": "Finishing high school as an adult in Tennessee",
      "summary": "Who runs adult education in Tennessee.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Tennessee",
          "text": "Division of Adult Education — State Department of Labor and Workforce Development runs adult education in Tennessee, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Division of Adult Education — State Department of Labor and Workforce Development",
            "url": "https://www.tn.gov/workforce/jobs-and-education/ae.html"
          }
        }
      ],
      "sources": [
        {
          "title": "Division of Adult Education — State Department of Labor and Workforce Development",
          "url": "https://www.tn.gov/workforce/jobs-and-education/ae.html"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Tennessee",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/tn"
        }
      ]
    },
    {
      "key": "texas-school",
      "revision": 1,
      "topic": "school",
      "region": "TX",
      "title": "Finishing high school as an adult in Texas",
      "summary": "Who runs adult education in Texas.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Texas",
          "text": "Texas Workforce Commission — Adult Education and Literacy runs adult education in Texas, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Texas Workforce Commission — Adult Education and Literacy",
            "url": "https://www.twc.texas.gov/programs/adult-education-literacy"
          }
        }
      ],
      "sources": [
        {
          "title": "Texas Workforce Commission — Adult Education and Literacy",
          "url": "https://www.twc.texas.gov/programs/adult-education-literacy"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Texas",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/tx"
        }
      ]
    },
    {
      "key": "utah-school",
      "revision": 1,
      "topic": "school",
      "region": "UT",
      "title": "Finishing high school as an adult in Utah",
      "summary": "Who runs adult education in Utah.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Utah",
          "text": "Adult Education Services — Utah State Board of Education runs adult education in Utah, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Adult Education Services — Utah State Board of Education",
            "url": "https://www.schools.utah.gov/adulteducation/"
          }
        }
      ],
      "sources": [
        {
          "title": "Adult Education Services — Utah State Board of Education",
          "url": "https://www.schools.utah.gov/adulteducation/"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Utah",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/ut"
        }
      ]
    },
    {
      "key": "vermont-school",
      "revision": 1,
      "topic": "school",
      "region": "VT",
      "title": "Finishing high school as an adult in Vermont",
      "summary": "Who runs adult education in Vermont.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Vermont",
          "text": "Vermont Agency of Education — Adult Education and Literacy runs adult education in Vermont, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Vermont Agency of Education — Adult Education and Literacy",
            "url": "https://education.vermont.gov/student-support/adult-education"
          }
        }
      ],
      "sources": [
        {
          "title": "Vermont Agency of Education — Adult Education and Literacy",
          "url": "https://education.vermont.gov/student-support/adult-education"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Vermont",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/vt"
        }
      ]
    },
    {
      "key": "virginia-school",
      "revision": 1,
      "topic": "school",
      "region": "VA",
      "title": "Finishing high school as an adult in Virginia",
      "summary": "Who runs adult education in Virginia.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Virginia",
          "text": "Office of Career, Technical, and Adult Education — Virginia Department of Education runs adult education in Virginia, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Office of Career, Technical, and Adult Education — Virginia Department of Education",
            "url": "https://www.doe.virginia.gov/teaching-learning-assessment/specialized-instruction/adult-education"
          }
        }
      ],
      "sources": [
        {
          "title": "Office of Career, Technical, and Adult Education — Virginia Department of Education",
          "url": "https://www.doe.virginia.gov/teaching-learning-assessment/specialized-instruction/adult-education"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Virginia",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/va"
        }
      ]
    },
    {
      "key": "washington-school",
      "revision": 1,
      "topic": "school",
      "region": "WA",
      "title": "Finishing high school as an adult in Washington",
      "summary": "Who runs adult education in Washington.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Washington",
          "text": "The U.S. Department of Education's contacts page for Washington lists its adult education office, which runs classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "U.S. Department of Education: State Contacts for Washington",
            "url": "https://www.ed.gov/about/contact-us/state-contacts/wa"
          }
        }
      ],
      "sources": [
        {
          "title": "U.S. Department of Education: State Contacts for Washington",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/wa"
        }
      ]
    },
    {
      "key": "west-virginia-school",
      "revision": 1,
      "topic": "school",
      "region": "WV",
      "title": "Finishing high school as an adult in West Virginia",
      "summary": "Who runs adult education in West Virginia.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in West Virginia",
          "text": "The U.S. Department of Education's contacts page for West Virginia lists its adult education office, which runs classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "U.S. Department of Education: State Contacts for West Virginia",
            "url": "https://www.ed.gov/about/contact-us/state-contacts/wv"
          }
        }
      ],
      "sources": [
        {
          "title": "U.S. Department of Education: State Contacts for West Virginia",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/wv"
        }
      ]
    },
    {
      "key": "wisconsin-school",
      "revision": 1,
      "topic": "school",
      "region": "WI",
      "title": "Finishing high school as an adult in Wisconsin",
      "summary": "Who runs adult education in Wisconsin.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Wisconsin",
          "text": "The U.S. Department of Education's contacts page for Wisconsin lists its adult education office, which runs classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "U.S. Department of Education: State Contacts for Wisconsin",
            "url": "https://www.ed.gov/about/contact-us/state-contacts/wi"
          }
        }
      ],
      "sources": [
        {
          "title": "U.S. Department of Education: State Contacts for Wisconsin",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/wi"
        }
      ]
    },
    {
      "key": "wyoming-school",
      "revision": 1,
      "topic": "school",
      "region": "WY",
      "title": "Finishing high school as an adult in Wyoming",
      "summary": "Who runs adult education in Wyoming.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "adult-education",
          "title": "Adult education in Wyoming",
          "text": "Adult Basic Education Office — Wyoming Community College Commission runs adult education in Wyoming, as listed by the U.S. Department of Education: classes to finish high school or prepare for a high school equivalency test.",
          "link": {
            "title": "Adult Basic Education Office — Wyoming Community College Commission",
            "url": "https://communitycolleges.wy.edu/adult-education-experience"
          }
        }
      ],
      "sources": [
        {
          "title": "Adult Basic Education Office — Wyoming Community College Commission",
          "url": "https://communitycolleges.wy.edu/adult-education-experience"
        },
        {
          "title": "U.S. Department of Education: State Contacts for Wyoming",
          "url": "https://www.ed.gov/about/contact-us/state-contacts/wy"
        }
      ]
    },
    {
      "key": "licence-after-exam",
      "revision": 1,
      "topic": "licences",
      "region": "US",
      "title": "After you pass: getting the licence",
      "summary": "Passing the exam is usually not the last step. Here is what normally comes next, and where to find your state's rules.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "license-finder",
          "title": "Find what your licence needs",
          "text": "Licence rules differ by state. CareerOneStop's License Finder searches by job, licence name or the state agency in charge.",
          "link": {
            "title": "CareerOneStop: License Finder",
            "url": "https://www.careeronestop.org/Toolkit/Training/find-licenses.aspx"
          },
          "fallback": "If the link doesn't open, search for the name of your job with your state and the words licensing board."
        },
        {
          "id": "apply-to-the-board",
          "title": "Apply to the state board",
          "text": "You normally apply to the state board or agency for the licence, pay its fee and wait for approval before you work. The board's own site lists the steps; check that its address ends in .gov."
        },
        {
          "id": "background-check",
          "title": "Background checks and fingerprints",
          "text": "Many licences, especially in health care, need a background check with fingerprints taken at an approved place."
        },
        {
          "id": "keep-it-current",
          "title": "Keep it current",
          "text": "Most licences must be renewed, and many need continuing education hours before you renew. Note your renewal date somewhere you will see it."
        }
      ],
      "sources": [
        {
          "title": "CareerOneStop: License Finder",
          "url": "https://www.careeronestop.org/Toolkit/Training/find-licenses.aspx"
        },
        {
          "title": "Florida Board of Nursing: Licensing",
          "url": "https://floridasnursing.gov/licensing/"
        }
      ]
    },
    {
      "key": "florida-licences",
      "revision": 1,
      "topic": "licences",
      "region": "FL",
      "title": "Licences in Florida",
      "summary": "Florida's licensing agencies, and what the nursing board says about timing.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "florida-dbpr",
          "title": "Trade and business licences (DBPR)",
          "text": "The Florida Department of Business and Professional Regulation licenses many trades and professions, such as real estate, cosmetology and barbers. Some of them apply and manage their licence online in its MyDBPR portal.",
          "link": {
            "title": "Florida Department of Business and Professional Regulation",
            "url": "https://www2.myfloridalicense.com/"
          },
          "fallback": "If the link doesn't open, search for Florida DBPR and check that the address is myfloridalicense.com."
        },
        {
          "id": "florida-health-licences",
          "title": "Health care licences",
          "text": "The Florida Department of Health's Medical Quality Assurance site is where health care practitioners apply for a licence, check their application and renew. Continuing education is checked when you renew.",
          "link": {
            "title": "FL HealthSource: Florida Department of Health, Medical Quality Assurance",
            "url": "https://flhealthsource.gov/"
          },
          "fallback": "If the link doesn't open, search for FL HealthSource."
        },
        {
          "id": "florida-health-screening",
          "title": "Background screening for health care",
          "text": "Since 1 July 2025, most health care practitioners need a background screening with Livescan fingerprints when they first apply and when they renew. It is done at an approved Livescan provider.",
          "link": {
            "title": "FL HealthSource: Initiate a Screening",
            "url": "https://www.flhealthsource.gov/background-screening/"
          },
          "fallback": "If the link doesn't open, go to flhealthsource.gov and search for background screening."
        },
        {
          "id": "florida-nursing",
          "title": "Nursing licences",
          "text": "The Florida Board of Nursing says an application can take two to six months and recommends that you don't accept a nursing job until you are licensed. Nursing licences are renewed every two years.",
          "link": {
            "title": "Florida Board of Nursing: Licensing",
            "url": "https://floridasnursing.gov/licensing/"
          },
          "fallback": "If the link doesn't open, search for Florida Board of Nursing licensing."
        }
      ],
      "sources": [
        {
          "title": "Florida Department of Business and Professional Regulation",
          "url": "https://www2.myfloridalicense.com/"
        },
        {
          "title": "FL HealthSource: Florida Department of Health, Medical Quality Assurance",
          "url": "https://flhealthsource.gov/"
        },
        {
          "title": "FL HealthSource: Initiate a Screening",
          "url": "https://www.flhealthsource.gov/background-screening/"
        },
        {
          "title": "Florida Board of Nursing: Licensing",
          "url": "https://floridasnursing.gov/licensing/"
        }
      ]
    },
    {
      "key": "alabama-licences",
      "revision": 1,
      "topic": "licences",
      "region": "AL",
      "title": "Licences in Alabama",
      "summary": "Who licenses nurses in Alabama. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Alabama Board of Nursing",
          "text": "A board that licenses nurses in Alabama, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Alabama Board of Nursing",
            "url": "https://www.abn.alabama.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Alabama Board of Nursing",
          "url": "https://www.abn.alabama.gov/"
        },
        {
          "title": "NCSBN: Alabama",
          "url": "https://www.ncsbn.org/bon-member-details/Alabama"
        }
      ]
    },
    {
      "key": "alaska-licences",
      "revision": 1,
      "topic": "licences",
      "region": "AK",
      "title": "Licences in Alaska",
      "summary": "Who licenses nurses in Alaska. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Alaska Board of Nursing",
          "text": "A board that licenses nurses in Alaska, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Alaska Board of Nursing",
            "url": "https://www.commerce.alaska.gov/web/cbpl/ProfessionalLicensing/BoardofNursing.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Alaska Board of Nursing",
          "url": "https://www.commerce.alaska.gov/web/cbpl/ProfessionalLicensing/BoardofNursing.aspx"
        },
        {
          "title": "NCSBN: Alaska",
          "url": "https://www.ncsbn.org/bon-member-details/Alaska"
        }
      ]
    },
    {
      "key": "arizona-licences",
      "revision": 1,
      "topic": "licences",
      "region": "AZ",
      "title": "Licences in Arizona",
      "summary": "Who licenses nurses in Arizona. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Arizona State Board of Nursing",
          "text": "A board that licenses nurses in Arizona, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Arizona State Board of Nursing",
            "url": "https://azbn.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Arizona State Board of Nursing",
          "url": "https://azbn.gov/"
        },
        {
          "title": "NCSBN: Arizona",
          "url": "https://www.ncsbn.org/bon-member-details/Arizona"
        }
      ]
    },
    {
      "key": "arkansas-licences",
      "revision": 1,
      "topic": "licences",
      "region": "AR",
      "title": "Licences in Arkansas",
      "summary": "Who licenses nurses in Arkansas. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Arkansas State Board of Nursing",
          "text": "A board that licenses nurses in Arkansas, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Arkansas State Board of Nursing",
            "url": "https://healthy.arkansas.gov/boards-commissions/boards/nursing-arkansas-state-board/"
          }
        }
      ],
      "sources": [
        {
          "title": "Arkansas State Board of Nursing",
          "url": "https://healthy.arkansas.gov/boards-commissions/boards/nursing-arkansas-state-board/"
        },
        {
          "title": "NCSBN: Arkansas",
          "url": "https://www.ncsbn.org/bon-member-details/Arkansas"
        }
      ]
    },
    {
      "key": "california-licences",
      "revision": 1,
      "topic": "licences",
      "region": "CA",
      "title": "Licences in California",
      "summary": "Who licenses nurses in California. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board-1",
          "title": "California Board of Registered Nursing",
          "text": "A board that licenses nurses in California, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "California Board of Registered Nursing",
            "url": "https://www.rn.ca.gov/"
          }
        },
        {
          "id": "nursing-board-2",
          "title": "California Board Of Vocational Nursing and Psychiatric Technicians",
          "text": "A board that licenses nurses in California, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "California Board Of Vocational Nursing and Psychiatric Technicians",
            "url": "https://www.bvnpt.ca.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "California Board of Registered Nursing",
          "url": "https://www.rn.ca.gov/"
        },
        {
          "title": "California Board Of Vocational Nursing and Psychiatric Technicians",
          "url": "https://www.bvnpt.ca.gov/"
        },
        {
          "title": "NCSBN: California",
          "url": "https://www.ncsbn.org/bon-member-details/California"
        }
      ]
    },
    {
      "key": "colorado-licences",
      "revision": 1,
      "topic": "licences",
      "region": "CO",
      "title": "Licences in Colorado",
      "summary": "Who licenses nurses in Colorado. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Colorado Board of Nursing",
          "text": "A board that licenses nurses in Colorado, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Colorado Board of Nursing",
            "url": "https://dpo.colorado.gov/Nursing"
          }
        }
      ],
      "sources": [
        {
          "title": "Colorado Board of Nursing",
          "url": "https://dpo.colorado.gov/Nursing"
        },
        {
          "title": "NCSBN: Colorado",
          "url": "https://www.ncsbn.org/bon-member-details/Colorado"
        }
      ]
    },
    {
      "key": "connecticut-licences",
      "revision": 1,
      "topic": "licences",
      "region": "CT",
      "title": "Licences in Connecticut",
      "summary": "Who licenses nurses in Connecticut. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Connecticut Board of Nurse Licensure",
          "text": "A board that licenses nurses in Connecticut, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Connecticut Board of Nurse Licensure",
            "url": "https://portal.ct.gov/dph/practitioner-licensing--investigations/plis/practitioner-licensing--investigations-section"
          }
        }
      ],
      "sources": [
        {
          "title": "Connecticut Board of Nurse Licensure",
          "url": "https://portal.ct.gov/dph/practitioner-licensing--investigations/plis/practitioner-licensing--investigations-section"
        },
        {
          "title": "NCSBN: Connecticut",
          "url": "https://www.ncsbn.org/bon-member-details/Connecticut"
        }
      ]
    },
    {
      "key": "delaware-licences",
      "revision": 1,
      "topic": "licences",
      "region": "DE",
      "title": "Licences in Delaware",
      "summary": "Who licenses nurses in Delaware. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Delaware Board of Nursing",
          "text": "A board that licenses nurses in Delaware, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Delaware Board of Nursing",
            "url": "https://dpr.delaware.gov/boards/nursing/"
          }
        }
      ],
      "sources": [
        {
          "title": "Delaware Board of Nursing",
          "url": "https://dpr.delaware.gov/boards/nursing/"
        },
        {
          "title": "NCSBN: Delaware",
          "url": "https://www.ncsbn.org/bon-member-details/Delaware"
        }
      ]
    },
    {
      "key": "district-of-columbia-licences",
      "revision": 1,
      "topic": "licences",
      "region": "DC",
      "title": "Licences in the District of Columbia",
      "summary": "Who licenses nurses in the District of Columbia. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "District of Columbia Board of Nursing",
          "text": "A board that licenses nurses in the District of Columbia, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "District of Columbia Board of Nursing",
            "url": "https://dchealth.dc.gov/bon"
          }
        }
      ],
      "sources": [
        {
          "title": "District of Columbia Board of Nursing",
          "url": "https://dchealth.dc.gov/bon"
        },
        {
          "title": "NCSBN: District of Columbia",
          "url": "https://www.ncsbn.org/bon-member-details/DistrictofColumbia"
        }
      ]
    },
    {
      "key": "georgia-licences",
      "revision": 1,
      "topic": "licences",
      "region": "GA",
      "title": "Licences in Georgia",
      "summary": "Who licenses nurses in Georgia. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Georgia Board of Nursing",
          "text": "A board that licenses nurses in Georgia, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Georgia Board of Nursing",
            "url": "https://sos.ga.gov/georgia-board-nursing"
          }
        }
      ],
      "sources": [
        {
          "title": "Georgia Board of Nursing",
          "url": "https://sos.ga.gov/georgia-board-nursing"
        },
        {
          "title": "NCSBN: Georgia",
          "url": "https://www.ncsbn.org/bon-member-details/Georgia"
        }
      ]
    },
    {
      "key": "hawaii-licences",
      "revision": 1,
      "topic": "licences",
      "region": "HI",
      "title": "Licences in Hawaii",
      "summary": "Who licenses nurses in Hawaii. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Hawaii Board of Nursing",
          "text": "A board that licenses nurses in Hawaii, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Hawaii Board of Nursing",
            "url": "https://cca.hawaii.gov/pvl/boards/nursing/"
          }
        }
      ],
      "sources": [
        {
          "title": "Hawaii Board of Nursing",
          "url": "https://cca.hawaii.gov/pvl/boards/nursing/"
        },
        {
          "title": "NCSBN: Hawaii",
          "url": "https://www.ncsbn.org/bon-member-details/Hawaii"
        }
      ]
    },
    {
      "key": "idaho-licences",
      "revision": 1,
      "topic": "licences",
      "region": "ID",
      "title": "Licences in Idaho",
      "summary": "Who licenses nurses in Idaho. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Idaho Board of Nursing",
          "text": "A board that licenses nurses in Idaho, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Idaho Board of Nursing",
            "url": "https://dopl.idaho.gov/bon/"
          }
        }
      ],
      "sources": [
        {
          "title": "Idaho Board of Nursing",
          "url": "https://dopl.idaho.gov/bon/"
        },
        {
          "title": "NCSBN: Idaho",
          "url": "https://www.ncsbn.org/bon-member-details/Idaho"
        }
      ]
    },
    {
      "key": "illinois-licences",
      "revision": 1,
      "topic": "licences",
      "region": "IL",
      "title": "Licences in Illinois",
      "summary": "Who licenses nurses in Illinois. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Illinois Board of Nursing",
          "text": "A board that licenses nurses in Illinois, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Illinois Board of Nursing",
            "url": "https://idfpr.illinois.gov/profs/nursing.html"
          }
        }
      ],
      "sources": [
        {
          "title": "Illinois Board of Nursing",
          "url": "https://idfpr.illinois.gov/profs/nursing.html"
        },
        {
          "title": "NCSBN: Illinois",
          "url": "https://www.ncsbn.org/bon-member-details/Illinois"
        }
      ]
    },
    {
      "key": "indiana-licences",
      "revision": 1,
      "topic": "licences",
      "region": "IN",
      "title": "Licences in Indiana",
      "summary": "Who licenses nurses in Indiana. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Indiana State Board of Nursing",
          "text": "A board that licenses nurses in Indiana, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Indiana State Board of Nursing",
            "url": "https://www.in.gov/pla/professions/nursing-home/"
          }
        }
      ],
      "sources": [
        {
          "title": "Indiana State Board of Nursing",
          "url": "https://www.in.gov/pla/professions/nursing-home/"
        },
        {
          "title": "NCSBN: Indiana",
          "url": "https://www.ncsbn.org/bon-member-details/Indiana"
        }
      ]
    },
    {
      "key": "iowa-licences",
      "revision": 1,
      "topic": "licences",
      "region": "IA",
      "title": "Licences in Iowa",
      "summary": "Who licenses nurses in Iowa. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Iowa Department of Inspections, Appeals, & Licensing",
          "text": "A board that licenses nurses in Iowa, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Iowa Department of Inspections, Appeals, & Licensing",
            "url": "https://dial.iowa.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Iowa Department of Inspections, Appeals, & Licensing",
          "url": "https://dial.iowa.gov/"
        },
        {
          "title": "NCSBN: Iowa",
          "url": "https://www.ncsbn.org/bon-member-details/Iowa"
        }
      ]
    },
    {
      "key": "kansas-licences",
      "revision": 1,
      "topic": "licences",
      "region": "KS",
      "title": "Licences in Kansas",
      "summary": "Who licenses nurses in Kansas. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Kansas State Board of Nursing",
          "text": "A board that licenses nurses in Kansas, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Kansas State Board of Nursing",
            "url": "https://ksbn.kansas.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Kansas State Board of Nursing",
          "url": "https://ksbn.kansas.gov/"
        },
        {
          "title": "NCSBN: Kansas",
          "url": "https://www.ncsbn.org/bon-member-details/Kansas"
        }
      ]
    },
    {
      "key": "kentucky-licences",
      "revision": 1,
      "topic": "licences",
      "region": "KY",
      "title": "Licences in Kentucky",
      "summary": "Who licenses nurses in Kentucky. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Kentucky Board of Nursing",
          "text": "A board that licenses nurses in Kentucky, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Kentucky Board of Nursing",
            "url": "https://kbn.ky.gov/Pages/index.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Kentucky Board of Nursing",
          "url": "https://kbn.ky.gov/Pages/index.aspx"
        },
        {
          "title": "NCSBN: Kentucky",
          "url": "https://www.ncsbn.org/bon-member-details/Kentucky"
        }
      ]
    },
    {
      "key": "louisiana-licences",
      "revision": 1,
      "topic": "licences",
      "region": "LA",
      "title": "Licences in Louisiana",
      "summary": "Who licenses nurses in Louisiana. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board-1",
          "title": "Louisiana State Board of Nursing",
          "text": "A board that licenses nurses in Louisiana, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Louisiana State Board of Nursing",
            "url": "https://www.lsbn.state.la.us/"
          }
        },
        {
          "id": "nursing-board-2",
          "title": "Louisiana State Board of Practical Nurse Examiners",
          "text": "A board that licenses nurses in Louisiana, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Louisiana State Board of Practical Nurse Examiners",
            "url": "https://www.lsbpne.la.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Louisiana State Board of Nursing",
          "url": "https://www.lsbn.state.la.us/"
        },
        {
          "title": "Louisiana State Board of Practical Nurse Examiners",
          "url": "https://www.lsbpne.la.gov/"
        },
        {
          "title": "NCSBN: Louisiana",
          "url": "https://www.ncsbn.org/bon-member-details/Louisiana"
        }
      ]
    },
    {
      "key": "maine-licences",
      "revision": 1,
      "topic": "licences",
      "region": "ME",
      "title": "Licences in Maine",
      "summary": "Who licenses nurses in Maine. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Maine State Board of Nursing",
          "text": "A board that licenses nurses in Maine, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Maine State Board of Nursing",
            "url": "https://www.maine.gov/boardofnursing/"
          }
        }
      ],
      "sources": [
        {
          "title": "Maine State Board of Nursing",
          "url": "https://www.maine.gov/boardofnursing/"
        },
        {
          "title": "NCSBN: Maine",
          "url": "https://www.ncsbn.org/bon-member-details/Maine"
        }
      ]
    },
    {
      "key": "maryland-licences",
      "revision": 1,
      "topic": "licences",
      "region": "MD",
      "title": "Licences in Maryland",
      "summary": "Who licenses nurses in Maryland. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Maryland Board of Nursing",
          "text": "A board that licenses nurses in Maryland, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Maryland Board of Nursing",
            "url": "https://health.maryland.gov/mbon/pages/default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Maryland Board of Nursing",
          "url": "https://health.maryland.gov/mbon/pages/default.aspx"
        },
        {
          "title": "NCSBN: Maryland",
          "url": "https://www.ncsbn.org/bon-member-details/Maryland"
        }
      ]
    },
    {
      "key": "massachusetts-licences",
      "revision": 1,
      "topic": "licences",
      "region": "MA",
      "title": "Licences in Massachusetts",
      "summary": "Who licenses nurses in Massachusetts. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Massachusetts Board of Registration in Nursing",
          "text": "A board that licenses nurses in Massachusetts, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Massachusetts Board of Registration in Nursing",
            "url": "https://www.mass.gov/orgs/board-of-registration-in-nursing"
          }
        }
      ],
      "sources": [
        {
          "title": "Massachusetts Board of Registration in Nursing",
          "url": "https://www.mass.gov/orgs/board-of-registration-in-nursing"
        },
        {
          "title": "NCSBN: Massachusetts",
          "url": "https://www.ncsbn.org/bon-member-details/Massachusetts"
        }
      ]
    },
    {
      "key": "michigan-licences",
      "revision": 1,
      "topic": "licences",
      "region": "MI",
      "title": "Licences in Michigan",
      "summary": "Who licenses nurses in Michigan. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Michigan Board of Nursing",
          "text": "A board that licenses nurses in Michigan, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Michigan Board of Nursing",
            "url": "https://www.michigan.gov/lara/bureau-list/bpl/health/hp-lic-health-prof/nursing"
          }
        }
      ],
      "sources": [
        {
          "title": "Michigan Board of Nursing",
          "url": "https://www.michigan.gov/lara/bureau-list/bpl/health/hp-lic-health-prof/nursing"
        },
        {
          "title": "NCSBN: Michigan",
          "url": "https://www.ncsbn.org/bon-member-details/Michigan"
        }
      ]
    },
    {
      "key": "minnesota-licences",
      "revision": 1,
      "topic": "licences",
      "region": "MN",
      "title": "Licences in Minnesota",
      "summary": "Who licenses nurses in Minnesota. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Minnesota Board of Nursing",
          "text": "A board that licenses nurses in Minnesota, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Minnesota Board of Nursing",
            "url": "https://mn.gov/boards/nursing/"
          }
        }
      ],
      "sources": [
        {
          "title": "Minnesota Board of Nursing",
          "url": "https://mn.gov/boards/nursing/"
        },
        {
          "title": "NCSBN: Minnesota",
          "url": "https://www.ncsbn.org/bon-member-details/Minnesota"
        }
      ]
    },
    {
      "key": "mississippi-licences",
      "revision": 1,
      "topic": "licences",
      "region": "MS",
      "title": "Licences in Mississippi",
      "summary": "Who licenses nurses in Mississippi. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Mississippi Board of Nursing",
          "text": "A board that licenses nurses in Mississippi, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Mississippi Board of Nursing",
            "url": "https://www.msbn.ms.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Mississippi Board of Nursing",
          "url": "https://www.msbn.ms.gov/"
        },
        {
          "title": "NCSBN: Mississippi",
          "url": "https://www.ncsbn.org/bon-member-details/Mississippi"
        }
      ]
    },
    {
      "key": "missouri-licences",
      "revision": 1,
      "topic": "licences",
      "region": "MO",
      "title": "Licences in Missouri",
      "summary": "Who licenses nurses in Missouri. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Missouri State Board of Nursing",
          "text": "A board that licenses nurses in Missouri, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Missouri State Board of Nursing",
            "url": "https://pr.mo.gov/nursing.asp"
          }
        }
      ],
      "sources": [
        {
          "title": "Missouri State Board of Nursing",
          "url": "https://pr.mo.gov/nursing.asp"
        },
        {
          "title": "NCSBN: Missouri",
          "url": "https://www.ncsbn.org/bon-member-details/Missouri"
        }
      ]
    },
    {
      "key": "montana-licences",
      "revision": 1,
      "topic": "licences",
      "region": "MT",
      "title": "Licences in Montana",
      "summary": "Who licenses nurses in Montana. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Montana Board of Nursing",
          "text": "A board that licenses nurses in Montana, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Montana Board of Nursing",
            "url": "https://boards.bsd.dli.mt.gov/nursing/"
          }
        }
      ],
      "sources": [
        {
          "title": "Montana Board of Nursing",
          "url": "https://boards.bsd.dli.mt.gov/nursing/"
        },
        {
          "title": "NCSBN: Montana",
          "url": "https://www.ncsbn.org/bon-member-details/Montana"
        }
      ]
    },
    {
      "key": "nebraska-licences",
      "revision": 1,
      "topic": "licences",
      "region": "NE",
      "title": "Licences in Nebraska",
      "summary": "Who licenses nurses in Nebraska. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Nebraska Board Of Nursing",
          "text": "A board that licenses nurses in Nebraska, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Nebraska Board Of Nursing",
            "url": "https://dhhs.ne.gov/licensure/Pages/Nurse-Licensing.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Nebraska Board Of Nursing",
          "url": "https://dhhs.ne.gov/licensure/Pages/Nurse-Licensing.aspx"
        },
        {
          "title": "NCSBN: Nebraska",
          "url": "https://www.ncsbn.org/bon-member-details/Nebraska"
        }
      ]
    },
    {
      "key": "nevada-licences",
      "revision": 1,
      "topic": "licences",
      "region": "NV",
      "title": "Licences in Nevada",
      "summary": "Who licenses nurses in Nevada. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Nevada State Board of Nursing",
          "text": "A board that licenses nurses in Nevada, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Nevada State Board of Nursing",
            "url": "https://nevadanursingboard.org/"
          }
        }
      ],
      "sources": [
        {
          "title": "Nevada State Board of Nursing",
          "url": "https://nevadanursingboard.org/"
        },
        {
          "title": "NCSBN: Nevada",
          "url": "https://www.ncsbn.org/bon-member-details/Nevada"
        }
      ]
    },
    {
      "key": "new-hampshire-licences",
      "revision": 1,
      "topic": "licences",
      "region": "NH",
      "title": "Licences in New Hampshire",
      "summary": "Who licenses nurses in New Hampshire. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "New Hampshire Board of Nursing",
          "text": "A board that licenses nurses in New Hampshire, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "New Hampshire Board of Nursing",
            "url": "https://www.oplc.nh.gov/new-hampshire-board-nursing"
          }
        }
      ],
      "sources": [
        {
          "title": "New Hampshire Board of Nursing",
          "url": "https://www.oplc.nh.gov/new-hampshire-board-nursing"
        },
        {
          "title": "NCSBN: New Hampshire",
          "url": "https://www.ncsbn.org/bon-member-details/NewHampshire"
        }
      ]
    },
    {
      "key": "new-jersey-licences",
      "revision": 1,
      "topic": "licences",
      "region": "NJ",
      "title": "Licences in New Jersey",
      "summary": "Who licenses nurses in New Jersey. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "New Jersey Board of Nursing",
          "text": "A board that licenses nurses in New Jersey, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "New Jersey Board of Nursing",
            "url": "https://www.njconsumeraffairs.gov/nur/Pages/default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "New Jersey Board of Nursing",
          "url": "https://www.njconsumeraffairs.gov/nur/Pages/default.aspx"
        },
        {
          "title": "NCSBN: New Jersey",
          "url": "https://www.ncsbn.org/bon-member-details/NewJersey"
        }
      ]
    },
    {
      "key": "new-mexico-licences",
      "revision": 1,
      "topic": "licences",
      "region": "NM",
      "title": "Licences in New Mexico",
      "summary": "Who licenses nurses in New Mexico. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "New Mexico Board of Nursing",
          "text": "A board that licenses nurses in New Mexico, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "New Mexico Board of Nursing",
            "url": "https://www.bon.nm.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "New Mexico Board of Nursing",
          "url": "https://www.bon.nm.gov/"
        },
        {
          "title": "NCSBN: New Mexico",
          "url": "https://www.ncsbn.org/bon-member-details/New-Mexico"
        }
      ]
    },
    {
      "key": "new-york-licences",
      "revision": 1,
      "topic": "licences",
      "region": "NY",
      "title": "Licences in New York",
      "summary": "Who licenses nurses in New York. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "New York State Board of Nursing",
          "text": "A board that licenses nurses in New York, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "New York State Board of Nursing",
            "url": "https://www.op.nysed.gov/registered-professional-nursing"
          }
        }
      ],
      "sources": [
        {
          "title": "New York State Board of Nursing",
          "url": "https://www.op.nysed.gov/registered-professional-nursing"
        },
        {
          "title": "NCSBN: New York",
          "url": "https://www.ncsbn.org/bon-member-details/NewYork"
        }
      ]
    },
    {
      "key": "north-carolina-licences",
      "revision": 1,
      "topic": "licences",
      "region": "NC",
      "title": "Licences in North Carolina",
      "summary": "Who licenses nurses in North Carolina. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "North Carolina Board of Nursing",
          "text": "A board that licenses nurses in North Carolina, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "North Carolina Board of Nursing",
            "url": "https://www.ncbon.com/"
          }
        }
      ],
      "sources": [
        {
          "title": "North Carolina Board of Nursing",
          "url": "https://www.ncbon.com/"
        },
        {
          "title": "NCSBN: North Carolina",
          "url": "https://www.ncsbn.org/bon-member-details/NorthCarolina"
        }
      ]
    },
    {
      "key": "north-dakota-licences",
      "revision": 1,
      "topic": "licences",
      "region": "ND",
      "title": "Licences in North Dakota",
      "summary": "Who licenses nurses in North Dakota. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "North Dakota Board of Nursing",
          "text": "A board that licenses nurses in North Dakota, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "North Dakota Board of Nursing",
            "url": "https://ndbon.org/"
          }
        }
      ],
      "sources": [
        {
          "title": "North Dakota Board of Nursing",
          "url": "https://ndbon.org/"
        },
        {
          "title": "NCSBN: North Dakota",
          "url": "https://www.ncsbn.org/bon-member-details/NorthDakota"
        }
      ]
    },
    {
      "key": "ohio-licences",
      "revision": 1,
      "topic": "licences",
      "region": "OH",
      "title": "Licences in Ohio",
      "summary": "Who licenses nurses in Ohio. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Ohio Board of Nursing",
          "text": "A board that licenses nurses in Ohio, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Ohio Board of Nursing",
            "url": "https://nursing.ohio.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Ohio Board of Nursing",
          "url": "https://nursing.ohio.gov/"
        },
        {
          "title": "NCSBN: Ohio",
          "url": "https://www.ncsbn.org/bon-member-details/Ohio"
        }
      ]
    },
    {
      "key": "oklahoma-licences",
      "revision": 1,
      "topic": "licences",
      "region": "OK",
      "title": "Licences in Oklahoma",
      "summary": "Who licenses nurses in Oklahoma. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Oklahoma Board of Nursing",
          "text": "A board that licenses nurses in Oklahoma, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Oklahoma Board of Nursing",
            "url": "https://oklahoma.gov/nursing.html"
          }
        }
      ],
      "sources": [
        {
          "title": "Oklahoma Board of Nursing",
          "url": "https://oklahoma.gov/nursing.html"
        },
        {
          "title": "NCSBN: Oklahoma",
          "url": "https://www.ncsbn.org/bon-member-details/Oklahoma"
        }
      ]
    },
    {
      "key": "oregon-licences",
      "revision": 1,
      "topic": "licences",
      "region": "OR",
      "title": "Licences in Oregon",
      "summary": "Who licenses nurses in Oregon. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Oregon State Board of Nursing",
          "text": "A board that licenses nurses in Oregon, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Oregon State Board of Nursing",
            "url": "https://www.oregon.gov/osbn/Pages/index.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Oregon State Board of Nursing",
          "url": "https://www.oregon.gov/osbn/Pages/index.aspx"
        },
        {
          "title": "NCSBN: Oregon",
          "url": "https://www.ncsbn.org/bon-member-details/Oregon"
        }
      ]
    },
    {
      "key": "pennsylvania-licences",
      "revision": 1,
      "topic": "licences",
      "region": "PA",
      "title": "Licences in Pennsylvania",
      "summary": "Who licenses nurses in Pennsylvania. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Pennsylvania State Board of Nursing",
          "text": "A board that licenses nurses in Pennsylvania, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Pennsylvania State Board of Nursing",
            "url": "https://www.pa.gov/agencies/dos/department-and-offices/bpoa/boards-commissions/nursing"
          }
        }
      ],
      "sources": [
        {
          "title": "Pennsylvania State Board of Nursing",
          "url": "https://www.pa.gov/agencies/dos/department-and-offices/bpoa/boards-commissions/nursing"
        },
        {
          "title": "NCSBN: Pennsylvania",
          "url": "https://www.ncsbn.org/bon-member-details/Pennsylvania"
        }
      ]
    },
    {
      "key": "rhode-island-licences",
      "revision": 1,
      "topic": "licences",
      "region": "RI",
      "title": "Licences in Rhode Island",
      "summary": "Who licenses nurses in Rhode Island. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Rhode Island Board of Nurse Registration and Nursing Education",
          "text": "A board that licenses nurses in Rhode Island, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Rhode Island Board of Nurse Registration and Nursing Education",
            "url": "https://health.ri.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Rhode Island Board of Nurse Registration and Nursing Education",
          "url": "https://health.ri.gov/"
        },
        {
          "title": "NCSBN: Rhode Island",
          "url": "https://www.ncsbn.org/bon-member-details/RhodeIsland"
        }
      ]
    },
    {
      "key": "south-carolina-licences",
      "revision": 1,
      "topic": "licences",
      "region": "SC",
      "title": "Licences in South Carolina",
      "summary": "Who licenses nurses in South Carolina. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "South Carolina Board of Nursing",
          "text": "A board that licenses nurses in South Carolina, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "South Carolina Board of Nursing",
            "url": "https://llr.sc.gov/nurse/"
          }
        }
      ],
      "sources": [
        {
          "title": "South Carolina Board of Nursing",
          "url": "https://llr.sc.gov/nurse/"
        },
        {
          "title": "NCSBN: South Carolina",
          "url": "https://www.ncsbn.org/bon-member-details/SouthCarolina"
        }
      ]
    },
    {
      "key": "south-dakota-licences",
      "revision": 1,
      "topic": "licences",
      "region": "SD",
      "title": "Licences in South Dakota",
      "summary": "Who licenses nurses in South Dakota. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "South Dakota Board of Nursing",
          "text": "A board that licenses nurses in South Dakota, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "South Dakota Board of Nursing",
            "url": "https://www.sdbon.org/"
          }
        }
      ],
      "sources": [
        {
          "title": "South Dakota Board of Nursing",
          "url": "https://www.sdbon.org/"
        },
        {
          "title": "NCSBN: South Dakota",
          "url": "https://www.ncsbn.org/bon-member-details/SouthDakota"
        }
      ]
    },
    {
      "key": "tennessee-licences",
      "revision": 1,
      "topic": "licences",
      "region": "TN",
      "title": "Licences in Tennessee",
      "summary": "Who licenses nurses in Tennessee. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Tennessee Board of Nursing",
          "text": "A board that licenses nurses in Tennessee, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Tennessee Board of Nursing",
            "url": "https://www.tn.gov/health/licensure/nurs.html"
          }
        }
      ],
      "sources": [
        {
          "title": "Tennessee Board of Nursing",
          "url": "https://www.tn.gov/health/licensure/nurs.html"
        },
        {
          "title": "NCSBN: Tennessee",
          "url": "https://www.ncsbn.org/bon-member-details/Tennessee"
        }
      ]
    },
    {
      "key": "texas-licences",
      "revision": 1,
      "topic": "licences",
      "region": "TX",
      "title": "Licences in Texas",
      "summary": "Who licenses nurses in Texas. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Texas Board of Nursing",
          "text": "A board that licenses nurses in Texas, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Texas Board of Nursing",
            "url": "https://www.bon.texas.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Texas Board of Nursing",
          "url": "https://www.bon.texas.gov/"
        },
        {
          "title": "NCSBN: Texas",
          "url": "https://www.ncsbn.org/bon-member-details/Texas"
        }
      ]
    },
    {
      "key": "utah-licences",
      "revision": 1,
      "topic": "licences",
      "region": "UT",
      "title": "Licences in Utah",
      "summary": "Who licenses nurses in Utah. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Utah Board of Nursing and Certified Nurse Midwives",
          "text": "A board that licenses nurses in Utah, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Utah Board of Nursing and Certified Nurse Midwives",
            "url": "https://commerce.utah.gov/dopl/nursing/"
          }
        }
      ],
      "sources": [
        {
          "title": "Utah Board of Nursing and Certified Nurse Midwives",
          "url": "https://commerce.utah.gov/dopl/nursing/"
        },
        {
          "title": "NCSBN: Utah",
          "url": "https://www.ncsbn.org/bon-member-details/Utah"
        }
      ]
    },
    {
      "key": "vermont-licences",
      "revision": 1,
      "topic": "licences",
      "region": "VT",
      "title": "Licences in Vermont",
      "summary": "Who licenses nurses in Vermont. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Vermont State Board of Nursing",
          "text": "A board that licenses nurses in Vermont, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Vermont State Board of Nursing",
            "url": "https://sos.vermont.gov/nursing"
          }
        }
      ],
      "sources": [
        {
          "title": "Vermont State Board of Nursing",
          "url": "https://sos.vermont.gov/nursing"
        },
        {
          "title": "NCSBN: Vermont",
          "url": "https://www.ncsbn.org/bon-member-details/Vermont"
        }
      ]
    },
    {
      "key": "virginia-licences",
      "revision": 1,
      "topic": "licences",
      "region": "VA",
      "title": "Licences in Virginia",
      "summary": "Who licenses nurses in Virginia. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Virginia Board of Nursing",
          "text": "A board that licenses nurses in Virginia, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Virginia Board of Nursing",
            "url": "https://www.dhp.virginia.gov/Boards/Nursing/"
          }
        }
      ],
      "sources": [
        {
          "title": "Virginia Board of Nursing",
          "url": "https://www.dhp.virginia.gov/Boards/Nursing/"
        },
        {
          "title": "NCSBN: Virginia",
          "url": "https://www.ncsbn.org/bon-member-details/Virginia"
        }
      ]
    },
    {
      "key": "washington-licences",
      "revision": 1,
      "topic": "licences",
      "region": "WA",
      "title": "Licences in Washington",
      "summary": "Who licenses nurses in Washington. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Washington State Board of Nursing",
          "text": "A board that licenses nurses in Washington, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Washington State Board of Nursing",
            "url": "https://nursing.wa.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Washington State Board of Nursing",
          "url": "https://nursing.wa.gov/"
        },
        {
          "title": "NCSBN: Washington",
          "url": "https://www.ncsbn.org/bon-member-details/Washington"
        }
      ]
    },
    {
      "key": "west-virginia-licences",
      "revision": 1,
      "topic": "licences",
      "region": "WV",
      "title": "Licences in West Virginia",
      "summary": "Who licenses nurses in West Virginia. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board-1",
          "title": "West Virginia Board of Registered Nurses",
          "text": "A board that licenses nurses in West Virginia, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "West Virginia Board of Registered Nurses",
            "url": "https://wvrnboard.wv.gov/Pages/default.aspx"
          }
        },
        {
          "id": "nursing-board-2",
          "title": "West Virginia State Board of Examiners for Licensed Practical Nurses",
          "text": "A board that licenses nurses in West Virginia, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "West Virginia State Board of Examiners for Licensed Practical Nurses",
            "url": "https://lpnboard.wv.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "West Virginia Board of Registered Nurses",
          "url": "https://wvrnboard.wv.gov/Pages/default.aspx"
        },
        {
          "title": "West Virginia State Board of Examiners for Licensed Practical Nurses",
          "url": "https://lpnboard.wv.gov/"
        },
        {
          "title": "NCSBN: West Virginia",
          "url": "https://www.ncsbn.org/bon-member-details/WestVirginia"
        }
      ]
    },
    {
      "key": "wisconsin-licences",
      "revision": 1,
      "topic": "licences",
      "region": "WI",
      "title": "Licences in Wisconsin",
      "summary": "Who licenses nurses in Wisconsin. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Wisconsin Department of Safety and Professional Services",
          "text": "A board that licenses nurses in Wisconsin, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Wisconsin Department of Safety and Professional Services",
            "url": "https://dsps.wi.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Wisconsin Department of Safety and Professional Services",
          "url": "https://dsps.wi.gov/"
        },
        {
          "title": "NCSBN: Wisconsin",
          "url": "https://www.ncsbn.org/bon-member-details/Wisconsin"
        }
      ]
    },
    {
      "key": "wyoming-licences",
      "revision": 1,
      "topic": "licences",
      "region": "WY",
      "title": "Licences in Wyoming",
      "summary": "Who licenses nurses in Wyoming. For other jobs, see Find what your licence needs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "nursing-board",
          "title": "Wyoming State Board of Nursing",
          "text": "A board that licenses nurses in Wyoming, as listed by the National Council of State Boards of Nursing.",
          "link": {
            "title": "Wyoming State Board of Nursing",
            "url": "https://wsbn.wyo.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Wyoming State Board of Nursing",
          "url": "https://wsbn.wyo.gov/"
        },
        {
          "title": "NCSBN: Wyoming",
          "url": "https://www.ncsbn.org/bon-member-details/Wyoming"
        }
      ]
    },
    {
      "key": "start-a-business",
      "revision": 1,
      "topic": "business",
      "region": "US",
      "title": "Starting a business: the official steps",
      "summary": "Free official guides and free advice. You never need to pay anyone for forms the government gives you free.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "sba-launch",
          "title": "The SBA's launch steps",
          "text": "The U.S. Small Business Administration's guide covers each step: choose a location, a business structure and a name, register, get tax ID numbers, apply for licences and permits, and open a business bank account and get insurance.",
          "link": {
            "title": "U.S. Small Business Administration: Launch your business",
            "url": "https://www.sba.gov/counseling/launch-your-business/"
          },
          "fallback": "If the link doesn't open, go to sba.gov and search for launch your business."
        },
        {
          "id": "ein",
          "title": "A tax number (EIN) is free",
          "text": "Get an Employer Identification Number from the IRS online, free. You never have to pay for one; watch out for websites that charge.",
          "link": {
            "title": "IRS: Get an employer identification number",
            "url": "https://www.irs.gov/businesses/small-businesses-self-employed/get-an-employer-identification-number"
          },
          "fallback": "If the link doesn't open, go to irs.gov and search for EIN."
        },
        {
          "id": "score",
          "title": "A free mentor (SCORE)",
          "text": "SCORE matches you with a free volunteer business mentor near you and runs free online workshops.",
          "link": {
            "title": "SCORE: Free business mentoring",
            "url": "https://www.score.org/"
          },
          "fallback": "If the link doesn't open, search for SCORE business mentoring."
        },
        {
          "id": "sbdc",
          "title": "Free advice near you (SBDC)",
          "text": "Small Business Development Centers give free one-to-one advice and low-cost training. Find yours by ZIP code or state.",
          "link": {
            "title": "America's SBDC: Find your SBDC",
            "url": "https://americassbdc.org/find-your-sbdc/"
          },
          "fallback": "If the link doesn't open, search for small business development center with your state."
        },
        {
          "id": "business-offer-scams",
          "title": "Business offer scams",
          "text": "Be wary of offers that promise guaranteed income or a proven system, rush you to decide, keep asking for more money, or are more about recruiting people than selling something.",
          "link": {
            "title": "FTC Consumer Advice: When a business offer or coaching program is a scam",
            "url": "https://consumer.ftc.gov/articles/when-business-offer-or-coaching-program-scam"
          },
          "fallback": "If the link doesn't open, search for business offer scams on consumer.ftc.gov."
        }
      ],
      "sources": [
        {
          "title": "U.S. Small Business Administration: Launch your business",
          "url": "https://www.sba.gov/counseling/launch-your-business/"
        },
        {
          "title": "IRS: Get an employer identification number",
          "url": "https://www.irs.gov/businesses/small-businesses-self-employed/get-an-employer-identification-number"
        },
        {
          "title": "SCORE: Free business mentoring",
          "url": "https://www.score.org/"
        },
        {
          "title": "America's SBDC: Find your SBDC",
          "url": "https://americassbdc.org/find-your-sbdc/"
        },
        {
          "title": "FTC Consumer Advice: When a business offer or coaching program is a scam",
          "url": "https://consumer.ftc.gov/articles/when-business-offer-or-coaching-program-scam"
        }
      ]
    },
    {
      "key": "florida-business",
      "revision": 1,
      "topic": "business",
      "region": "FL",
      "title": "Starting a business in Florida",
      "summary": "Where Florida businesses register, and free help in every county.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "sunbiz",
          "title": "Register your business (Sunbiz)",
          "text": "The Florida Department of State's Division of Corporations, known as Sunbiz, is where you form a Florida LLC or corporation, register a fictitious (trade) name and file the yearly annual report.",
          "link": {
            "title": "Florida Department of State: Division of Corporations (Sunbiz)",
            "url": "https://dos.fl.gov/sunbiz/"
          },
          "fallback": "If the link doesn't open, search for Sunbiz and check that the address ends in fl.gov."
        },
        {
          "id": "florida-sales-tax",
          "title": "Sales tax registration",
          "text": "If you will sell taxable goods or services, register with the Florida Department of Revenue as a sales tax dealer before you start. You can apply online.",
          "link": {
            "title": "Florida Department of Revenue: Account Registration",
            "url": "https://floridarevenue.com/taxes/eservices/Pages/registration.aspx"
          },
          "fallback": "If the link doesn't open, go to floridarevenue.com and search for registration."
        },
        {
          "id": "florida-sbdc",
          "title": "Florida SBDC Network",
          "text": "No-cost, confidential business advice from more than 40 offices covering all 67 Florida counties.",
          "link": {
            "title": "Florida SBDC Network",
            "url": "https://floridasbdc.org/"
          },
          "fallback": "If the link doesn't open, search for Florida SBDC."
        }
      ],
      "sources": [
        {
          "title": "Florida Department of State: Division of Corporations (Sunbiz)",
          "url": "https://dos.fl.gov/sunbiz/"
        },
        {
          "title": "Florida Department of Revenue: Account Registration",
          "url": "https://floridarevenue.com/taxes/eservices/Pages/registration.aspx"
        },
        {
          "title": "Florida SBDC Network",
          "url": "https://floridasbdc.org/"
        }
      ]
    },
    {
      "key": "alabama-business",
      "revision": 1,
      "topic": "business",
      "region": "AL",
      "title": "Starting a business in Alabama",
      "summary": "Where to register a business in Alabama, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Alabama's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Alabama: business registration",
            "url": "https://www.alabamainteractive.org/sos/welcome.action"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Alabama Department of Revenue handles state taxes in Alabama, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Alabama Department of Revenue",
            "url": "https://www.revenue.alabama.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Alabama: business registration",
          "url": "https://www.alabamainteractive.org/sos/welcome.action"
        },
        {
          "title": "Alabama Department of Revenue",
          "url": "https://www.revenue.alabama.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "alaska-business",
      "revision": 1,
      "topic": "business",
      "region": "AK",
      "title": "Starting a business in Alaska",
      "summary": "Where to register a business in Alaska, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Alaska's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Alaska: business registration",
            "url": "https://www.commerce.alaska.gov/web/cbpl/Corporations.aspx"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "State of Alaska Department of Revenue handles state taxes in Alaska, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "State of Alaska Department of Revenue",
            "url": "https://dor.alaska.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Alaska: business registration",
          "url": "https://www.commerce.alaska.gov/web/cbpl/Corporations.aspx"
        },
        {
          "title": "State of Alaska Department of Revenue",
          "url": "https://dor.alaska.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "arizona-business",
      "revision": 1,
      "topic": "business",
      "region": "AZ",
      "title": "Starting a business in Arizona",
      "summary": "Where to register a business in Arizona, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Arizona's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Arizona: business registration",
            "url": "https://www.azcc.gov/"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Arizona Department of Revenue handles state taxes in Arizona, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Arizona Department of Revenue",
            "url": "https://azdor.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Arizona: business registration",
          "url": "https://www.azcc.gov/"
        },
        {
          "title": "Arizona Department of Revenue",
          "url": "https://azdor.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "arkansas-business",
      "revision": 1,
      "topic": "business",
      "region": "AR",
      "title": "Starting a business in Arkansas",
      "summary": "Where to register a business in Arkansas, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Arkansas's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Arkansas: business registration",
            "url": "https://www.sos.arkansas.gov/business-commercial-services-bcs"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Arkansas Department of Finance and Administration handles state taxes in Arkansas, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Arkansas Department of Finance and Administration",
            "url": "https://www.dfa.arkansas.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Arkansas: business registration",
          "url": "https://www.sos.arkansas.gov/business-commercial-services-bcs"
        },
        {
          "title": "Arkansas Department of Finance and Administration",
          "url": "https://www.dfa.arkansas.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "california-business",
      "revision": 1,
      "topic": "business",
      "region": "CA",
      "title": "Starting a business in California",
      "summary": "Where to register a business in California, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with California's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "California: business registration",
            "url": "https://www.sos.ca.gov/business-programs/business-entities"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "California Department of Tax And Fee Administration (CDTFA) handles state taxes in California, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "California Department of Tax And Fee Administration (CDTFA)",
            "url": "https://cdtfa.ca.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "California: business registration",
          "url": "https://www.sos.ca.gov/business-programs/business-entities"
        },
        {
          "title": "California Department of Tax And Fee Administration (CDTFA)",
          "url": "https://cdtfa.ca.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "colorado-business",
      "revision": 1,
      "topic": "business",
      "region": "CO",
      "title": "Starting a business in Colorado",
      "summary": "Where to register a business in Colorado, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Colorado's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Colorado: business registration",
            "url": "https://www.coloradosos.gov/pubs/business/businessHome.html"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Colorado Department of Revenue handles state taxes in Colorado, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Colorado Department of Revenue",
            "url": "https://tax.colorado.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Colorado: business registration",
          "url": "https://www.coloradosos.gov/pubs/business/businessHome.html"
        },
        {
          "title": "Colorado Department of Revenue",
          "url": "https://tax.colorado.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "connecticut-business",
      "revision": 1,
      "topic": "business",
      "region": "CT",
      "title": "Starting a business in Connecticut",
      "summary": "Where to register a business in Connecticut, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Connecticut's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Connecticut: business registration",
            "url": "https://portal.ct.gov/SOTS/Business-Services/BSD"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Connecticut Department of Revenue Services handles state taxes in Connecticut, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Connecticut Department of Revenue Services",
            "url": "https://portal.ct.gov/DRS"
          }
        }
      ],
      "sources": [
        {
          "title": "Connecticut: business registration",
          "url": "https://portal.ct.gov/SOTS/Business-Services/BSD"
        },
        {
          "title": "Connecticut Department of Revenue Services",
          "url": "https://portal.ct.gov/DRS"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "delaware-business",
      "revision": 1,
      "topic": "business",
      "region": "DE",
      "title": "Starting a business in Delaware",
      "summary": "Where to register a business in Delaware, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Delaware's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Delaware: business registration",
            "url": "https://corp.delaware.gov/"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Delaware Division of Revenue handles state taxes in Delaware, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Delaware Division of Revenue",
            "url": "https://revenue.delaware.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Delaware: business registration",
          "url": "https://corp.delaware.gov/"
        },
        {
          "title": "Delaware Division of Revenue",
          "url": "https://revenue.delaware.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "district-of-columbia-business",
      "revision": 1,
      "topic": "business",
      "region": "DC",
      "title": "Starting a business in the District of Columbia",
      "summary": "Where to register a business in the District of Columbia, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with the District of Columbia's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "The District of Columbia: business registration",
            "url": "https://dlcp.dc.gov/"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "DC Office of Tax and Revenue handles state taxes in the District of Columbia, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "DC Office of Tax and Revenue",
            "url": "https://otr.cfo.dc.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "The District of Columbia: business registration",
          "url": "https://dlcp.dc.gov/"
        },
        {
          "title": "DC Office of Tax and Revenue",
          "url": "https://otr.cfo.dc.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "georgia-business",
      "revision": 1,
      "topic": "business",
      "region": "GA",
      "title": "Starting a business in Georgia",
      "summary": "Where to register a business in Georgia, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Georgia's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Georgia: business registration",
            "url": "https://sos.ga.gov/index.php/corporations"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Georgia Department of Revenue handles state taxes in Georgia, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Georgia Department of Revenue",
            "url": "https://dor.georgia.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Georgia: business registration",
          "url": "https://sos.ga.gov/index.php/corporations"
        },
        {
          "title": "Georgia Department of Revenue",
          "url": "https://dor.georgia.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "hawaii-business",
      "revision": 1,
      "topic": "business",
      "region": "HI",
      "title": "Starting a business in Hawaii",
      "summary": "Where to register a business in Hawaii, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Hawaii's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Hawaii: business registration",
            "url": "https://cca.hawaii.gov/breg/"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Hawaii Department of Taxation handles state taxes in Hawaii, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Hawaii Department of Taxation",
            "url": "https://tax.hawaii.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Hawaii: business registration",
          "url": "https://cca.hawaii.gov/breg/"
        },
        {
          "title": "Hawaii Department of Taxation",
          "url": "https://tax.hawaii.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "idaho-business",
      "revision": 1,
      "topic": "business",
      "region": "ID",
      "title": "Starting a business in Idaho",
      "summary": "Where to register a business in Idaho, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Idaho's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Idaho: business registration",
            "url": "https://sosbiz.idaho.gov/"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Idaho State Tax Commission handles state taxes in Idaho, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Idaho State Tax Commission",
            "url": "https://tax.idaho.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Idaho: business registration",
          "url": "https://sosbiz.idaho.gov/"
        },
        {
          "title": "Idaho State Tax Commission",
          "url": "https://tax.idaho.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "illinois-business",
      "revision": 1,
      "topic": "business",
      "region": "IL",
      "title": "Starting a business in Illinois",
      "summary": "Where to register a business in Illinois, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Illinois's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Illinois: business registration",
            "url": "https://www.ilsos.gov/departments/business-services.html"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Illinois Department of Revenue handles state taxes in Illinois, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Illinois Department of Revenue",
            "url": "https://tax.illinois.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Illinois: business registration",
          "url": "https://www.ilsos.gov/departments/business-services.html"
        },
        {
          "title": "Illinois Department of Revenue",
          "url": "https://tax.illinois.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "indiana-business",
      "revision": 1,
      "topic": "business",
      "region": "IN",
      "title": "Starting a business in Indiana",
      "summary": "Where to register a business in Indiana, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Indiana's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Indiana: business registration",
            "url": "https://inbiz.in.gov/start"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Indiana Department of Revenue handles state taxes in Indiana, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Indiana Department of Revenue",
            "url": "https://www.in.gov/dor/"
          }
        }
      ],
      "sources": [
        {
          "title": "Indiana: business registration",
          "url": "https://inbiz.in.gov/start"
        },
        {
          "title": "Indiana Department of Revenue",
          "url": "https://www.in.gov/dor/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "iowa-business",
      "revision": 1,
      "topic": "business",
      "region": "IA",
      "title": "Starting a business in Iowa",
      "summary": "Where to register a business in Iowa, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Iowa's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Iowa: business registration",
            "url": "https://sos.iowa.gov/business-services"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Iowa Department of Revenue handles state taxes in Iowa, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Iowa Department of Revenue",
            "url": "https://revenue.iowa.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Iowa: business registration",
          "url": "https://sos.iowa.gov/business-services"
        },
        {
          "title": "Iowa Department of Revenue",
          "url": "https://revenue.iowa.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "kansas-business",
      "revision": 1,
      "topic": "business",
      "region": "KS",
      "title": "Starting a business in Kansas",
      "summary": "Where to register a business in Kansas, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Kansas's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Kansas: business registration",
            "url": "https://sos.ks.gov/businesses/register-a-business.html"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Kansas Department of Revenue handles state taxes in Kansas, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Kansas Department of Revenue",
            "url": "https://www.ksrevenue.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Kansas: business registration",
          "url": "https://sos.ks.gov/businesses/register-a-business.html"
        },
        {
          "title": "Kansas Department of Revenue",
          "url": "https://www.ksrevenue.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "kentucky-business",
      "revision": 1,
      "topic": "business",
      "region": "KY",
      "title": "Starting a business in Kentucky",
      "summary": "Where to register a business in Kentucky, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Kentucky's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Kentucky: business registration",
            "url": "https://www.sos.ky.gov/bus/Pages/default.aspx"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Kentucky Department of Revenue handles state taxes in Kentucky, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Kentucky Department of Revenue",
            "url": "https://revenue.ky.gov/Pages/index.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Kentucky: business registration",
          "url": "https://www.sos.ky.gov/bus/Pages/default.aspx"
        },
        {
          "title": "Kentucky Department of Revenue",
          "url": "https://revenue.ky.gov/Pages/index.aspx"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "louisiana-business",
      "revision": 1,
      "topic": "business",
      "region": "LA",
      "title": "Starting a business in Louisiana",
      "summary": "Where to register a business in Louisiana, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Louisiana's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Louisiana: business registration",
            "url": "https://www.sos.la.gov/business-services/start-a-business"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Louisiana Department of Revenue handles state taxes in Louisiana, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Louisiana Department of Revenue",
            "url": "https://revenue.louisiana.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Louisiana: business registration",
          "url": "https://www.sos.la.gov/business-services/start-a-business"
        },
        {
          "title": "Louisiana Department of Revenue",
          "url": "https://revenue.louisiana.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "maine-business",
      "revision": 1,
      "topic": "business",
      "region": "ME",
      "title": "Starting a business in Maine",
      "summary": "Where to register a business in Maine, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Maine's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Maine: business registration",
            "url": "https://www.maine.gov/sos/corporations-commissions/corporations-business-services"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Maine Revenue Services handles state taxes in Maine, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Maine Revenue Services",
            "url": "https://www.maine.gov/revenue/"
          }
        }
      ],
      "sources": [
        {
          "title": "Maine: business registration",
          "url": "https://www.maine.gov/sos/corporations-commissions/corporations-business-services"
        },
        {
          "title": "Maine Revenue Services",
          "url": "https://www.maine.gov/revenue/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "maryland-business",
      "revision": 1,
      "topic": "business",
      "region": "MD",
      "title": "Starting a business in Maryland",
      "summary": "Where to register a business in Maryland, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Maryland's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Maryland: business registration",
            "url": "https://businessexpress.maryland.gov/"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Comptroller of Maryland handles state taxes in Maryland, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Comptroller of Maryland",
            "url": "https://www.marylandcomptroller.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Maryland: business registration",
          "url": "https://businessexpress.maryland.gov/"
        },
        {
          "title": "Comptroller of Maryland",
          "url": "https://www.marylandcomptroller.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "massachusetts-business",
      "revision": 1,
      "topic": "business",
      "region": "MA",
      "title": "Starting a business in Massachusetts",
      "summary": "Where to register a business in Massachusetts, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Massachusetts's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Massachusetts: business registration",
            "url": "https://www.sec.state.ma.us/divisions/corporations/corporations.htm"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Massachusetts Department of Revenue handles state taxes in Massachusetts, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Massachusetts Department of Revenue",
            "url": "https://www.mass.gov/orgs/massachusetts-department-of-revenue"
          }
        }
      ],
      "sources": [
        {
          "title": "Massachusetts: business registration",
          "url": "https://www.sec.state.ma.us/divisions/corporations/corporations.htm"
        },
        {
          "title": "Massachusetts Department of Revenue",
          "url": "https://www.mass.gov/orgs/massachusetts-department-of-revenue"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "michigan-business",
      "revision": 1,
      "topic": "business",
      "region": "MI",
      "title": "Starting a business in Michigan",
      "summary": "Where to register a business in Michigan, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Michigan's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Michigan: business registration",
            "url": "https://www.michigan.gov/en/lara/bureau-list/cscl/corps"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Michigan Department of Treasury handles state taxes in Michigan, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Michigan Department of Treasury",
            "url": "https://www.michigan.gov/treasury"
          }
        }
      ],
      "sources": [
        {
          "title": "Michigan: business registration",
          "url": "https://www.michigan.gov/en/lara/bureau-list/cscl/corps"
        },
        {
          "title": "Michigan Department of Treasury",
          "url": "https://www.michigan.gov/treasury"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "minnesota-business",
      "revision": 1,
      "topic": "business",
      "region": "MN",
      "title": "Starting a business in Minnesota",
      "summary": "Where to register a business in Minnesota, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Minnesota's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Minnesota: business registration",
            "url": "https://sos.mn.gov/business-liens/start-a-business/how-to-register-your-business/"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Minnesota Department of Revenue handles state taxes in Minnesota, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Minnesota Department of Revenue",
            "url": "https://www.revenue.state.mn.us/"
          }
        }
      ],
      "sources": [
        {
          "title": "Minnesota: business registration",
          "url": "https://sos.mn.gov/business-liens/start-a-business/how-to-register-your-business/"
        },
        {
          "title": "Minnesota Department of Revenue",
          "url": "https://www.revenue.state.mn.us/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "mississippi-business",
      "revision": 1,
      "topic": "business",
      "region": "MS",
      "title": "Starting a business in Mississippi",
      "summary": "Where to register a business in Mississippi, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Mississippi's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Mississippi: business registration",
            "url": "https://www.ms.gov/sos/onestopshop"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Mississippi Department of Revenue handles state taxes in Mississippi, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Mississippi Department of Revenue",
            "url": "https://www.dor.ms.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Mississippi: business registration",
          "url": "https://www.ms.gov/sos/onestopshop"
        },
        {
          "title": "Mississippi Department of Revenue",
          "url": "https://www.dor.ms.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "missouri-business",
      "revision": 1,
      "topic": "business",
      "region": "MO",
      "title": "Starting a business in Missouri",
      "summary": "Where to register a business in Missouri, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Missouri's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Missouri: business registration",
            "url": "https://www.sos.mo.gov/business/corporations/"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Missouri Department of Revenue handles state taxes in Missouri, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Missouri Department of Revenue",
            "url": "https://dor.mo.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Missouri: business registration",
          "url": "https://www.sos.mo.gov/business/corporations/"
        },
        {
          "title": "Missouri Department of Revenue",
          "url": "https://dor.mo.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "montana-business",
      "revision": 1,
      "topic": "business",
      "region": "MT",
      "title": "Starting a business in Montana",
      "summary": "Where to register a business in Montana, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Montana's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Montana: business registration",
            "url": "https://sosmt.gov/business/"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Montana Department of Revenue handles state taxes in Montana, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Montana Department of Revenue",
            "url": "https://revenue.mt.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Montana: business registration",
          "url": "https://sosmt.gov/business/"
        },
        {
          "title": "Montana Department of Revenue",
          "url": "https://revenue.mt.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "nebraska-business",
      "revision": 1,
      "topic": "business",
      "region": "NE",
      "title": "Starting a business in Nebraska",
      "summary": "Where to register a business in Nebraska, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Nebraska's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Nebraska: business registration",
            "url": "https://sos.nebraska.gov/new-online-business-filing-system"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Nebraska Department of Revenue handles state taxes in Nebraska, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Nebraska Department of Revenue",
            "url": "https://revenue.nebraska.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Nebraska: business registration",
          "url": "https://sos.nebraska.gov/new-online-business-filing-system"
        },
        {
          "title": "Nebraska Department of Revenue",
          "url": "https://revenue.nebraska.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "nevada-business",
      "revision": 1,
      "topic": "business",
      "region": "NV",
      "title": "Starting a business in Nevada",
      "summary": "Where to register a business in Nevada, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Nevada's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Nevada: business registration",
            "url": "https://www.nvsos.gov/sos/businesses"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "State of Nevada Department of Taxation handles state taxes in Nevada, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "State of Nevada Department of Taxation",
            "url": "https://tax.nv.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Nevada: business registration",
          "url": "https://www.nvsos.gov/sos/businesses"
        },
        {
          "title": "State of Nevada Department of Taxation",
          "url": "https://tax.nv.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "new-hampshire-business",
      "revision": 1,
      "topic": "business",
      "region": "NH",
      "title": "Starting a business in New Hampshire",
      "summary": "Where to register a business in New Hampshire, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with New Hampshire's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "New Hampshire: business registration",
            "url": "https://www.sos.nh.gov/corporations-0"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "New Hampshire Department of Revenue Administration handles state taxes in New Hampshire, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "New Hampshire Department of Revenue Administration",
            "url": "https://www.revenue.nh.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "New Hampshire: business registration",
          "url": "https://www.sos.nh.gov/corporations-0"
        },
        {
          "title": "New Hampshire Department of Revenue Administration",
          "url": "https://www.revenue.nh.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "new-jersey-business",
      "revision": 1,
      "topic": "business",
      "region": "NJ",
      "title": "Starting a business in New Jersey",
      "summary": "Where to register a business in New Jersey, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with New Jersey's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "New Jersey: business registration",
            "url": "https://www.nj.gov/treasury/taxation/br1.shtml"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "New Jersey Division of Taxation handles state taxes in New Jersey, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "New Jersey Division of Taxation",
            "url": "https://www.nj.gov/treasury/taxation/"
          }
        }
      ],
      "sources": [
        {
          "title": "New Jersey: business registration",
          "url": "https://www.nj.gov/treasury/taxation/br1.shtml"
        },
        {
          "title": "New Jersey Division of Taxation",
          "url": "https://www.nj.gov/treasury/taxation/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "new-mexico-business",
      "revision": 1,
      "topic": "business",
      "region": "NM",
      "title": "Starting a business in New Mexico",
      "summary": "Where to register a business in New Mexico, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with New Mexico's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "New Mexico: business registration",
            "url": "https://enterprise.sos.nm.gov/"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "New Mexico Taxation and Revenue Department handles state taxes in New Mexico, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "New Mexico Taxation and Revenue Department",
            "url": "https://www.tax.newmexico.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "New Mexico: business registration",
          "url": "https://enterprise.sos.nm.gov/"
        },
        {
          "title": "New Mexico Taxation and Revenue Department",
          "url": "https://www.tax.newmexico.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "new-york-business",
      "revision": 1,
      "topic": "business",
      "region": "NY",
      "title": "Starting a business in New York",
      "summary": "Where to register a business in New York, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with New York's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "New York: business registration",
            "url": "https://dos.ny.gov/form-corporation-or-business"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "New York Department of Taxation and Finance handles state taxes in New York, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "New York Department of Taxation and Finance",
            "url": "https://www.tax.ny.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "New York: business registration",
          "url": "https://dos.ny.gov/form-corporation-or-business"
        },
        {
          "title": "New York Department of Taxation and Finance",
          "url": "https://www.tax.ny.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "north-carolina-business",
      "revision": 1,
      "topic": "business",
      "region": "NC",
      "title": "Starting a business in North Carolina",
      "summary": "Where to register a business in North Carolina, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with North Carolina's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "North Carolina: business registration",
            "url": "https://www.sosnc.gov/divisions/business_registration"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "North Carolina Department of Revenue handles state taxes in North Carolina, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "North Carolina Department of Revenue",
            "url": "https://www.ncdor.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "North Carolina: business registration",
          "url": "https://www.sosnc.gov/divisions/business_registration"
        },
        {
          "title": "North Carolina Department of Revenue",
          "url": "https://www.ncdor.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "north-dakota-business",
      "revision": 1,
      "topic": "business",
      "region": "ND",
      "title": "Starting a business in North Dakota",
      "summary": "Where to register a business in North Dakota, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with North Dakota's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "North Dakota: business registration",
            "url": "https://www.sos.nd.gov/"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "North Dakota Office of the State Tax Commissioner handles state taxes in North Dakota, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "North Dakota Office of the State Tax Commissioner",
            "url": "https://www.tax.nd.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "North Dakota: business registration",
          "url": "https://www.sos.nd.gov/"
        },
        {
          "title": "North Dakota Office of the State Tax Commissioner",
          "url": "https://www.tax.nd.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "ohio-business",
      "revision": 1,
      "topic": "business",
      "region": "OH",
      "title": "Starting a business in Ohio",
      "summary": "Where to register a business in Ohio, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Ohio's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Ohio: business registration",
            "url": "https://www.ohiosos.gov/business"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Ohio Department of Taxation handles state taxes in Ohio, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Ohio Department of Taxation",
            "url": "https://tax.ohio.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Ohio: business registration",
          "url": "https://www.ohiosos.gov/business"
        },
        {
          "title": "Ohio Department of Taxation",
          "url": "https://tax.ohio.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "oklahoma-business",
      "revision": 1,
      "topic": "business",
      "region": "OK",
      "title": "Starting a business in Oklahoma",
      "summary": "Where to register a business in Oklahoma, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Oklahoma's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Oklahoma: business registration",
            "url": "https://oklahoma.gov/sos.html"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Oklahoma Tax Commission handles state taxes in Oklahoma, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Oklahoma Tax Commission",
            "url": "https://oklahoma.gov/tax.html"
          }
        }
      ],
      "sources": [
        {
          "title": "Oklahoma: business registration",
          "url": "https://oklahoma.gov/sos.html"
        },
        {
          "title": "Oklahoma Tax Commission",
          "url": "https://oklahoma.gov/tax.html"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "oregon-business",
      "revision": 1,
      "topic": "business",
      "region": "OR",
      "title": "Starting a business in Oregon",
      "summary": "Where to register a business in Oregon, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Oregon's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Oregon: business registration",
            "url": "https://sos.oregon.gov/business/register/Pages/default.aspx"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Oregon Department of Revenue handles state taxes in Oregon, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Oregon Department of Revenue",
            "url": "https://www.oregon.gov/DOR/Pages/index.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Oregon: business registration",
          "url": "https://sos.oregon.gov/business/register/Pages/default.aspx"
        },
        {
          "title": "Oregon Department of Revenue",
          "url": "https://www.oregon.gov/DOR/Pages/index.aspx"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "pennsylvania-business",
      "revision": 1,
      "topic": "business",
      "region": "PA",
      "title": "Starting a business in Pennsylvania",
      "summary": "Where to register a business in Pennsylvania, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Pennsylvania's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Pennsylvania: business registration",
            "url": "https://www.pa.gov/agencies/dos/programs/business"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Pennsylvania Department of Revenue handles state taxes in Pennsylvania, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Pennsylvania Department of Revenue",
            "url": "https://www.pa.gov/agencies/revenue"
          }
        }
      ],
      "sources": [
        {
          "title": "Pennsylvania: business registration",
          "url": "https://www.pa.gov/agencies/dos/programs/business"
        },
        {
          "title": "Pennsylvania Department of Revenue",
          "url": "https://www.pa.gov/agencies/revenue"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "rhode-island-business",
      "revision": 1,
      "topic": "business",
      "region": "RI",
      "title": "Starting a business in Rhode Island",
      "summary": "Where to register a business in Rhode Island, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Rhode Island's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Rhode Island: business registration",
            "url": "https://www.sos.ri.gov/divisions/business-services"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "State of Rhode Island Department of Taxation handles state taxes in Rhode Island, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "State of Rhode Island Department of Taxation",
            "url": "https://tax.ri.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Rhode Island: business registration",
          "url": "https://www.sos.ri.gov/divisions/business-services"
        },
        {
          "title": "State of Rhode Island Department of Taxation",
          "url": "https://tax.ri.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "south-carolina-business",
      "revision": 1,
      "topic": "business",
      "region": "SC",
      "title": "Starting a business in South Carolina",
      "summary": "Where to register a business in South Carolina, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with South Carolina's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "South Carolina: business registration",
            "url": "https://sos.sc.gov/online-filings/business-entities"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "South Carolina Department of Revenue handles state taxes in South Carolina, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "South Carolina Department of Revenue",
            "url": "https://dor.sc.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "South Carolina: business registration",
          "url": "https://sos.sc.gov/online-filings/business-entities"
        },
        {
          "title": "South Carolina Department of Revenue",
          "url": "https://dor.sc.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "south-dakota-business",
      "revision": 1,
      "topic": "business",
      "region": "SD",
      "title": "Starting a business in South Dakota",
      "summary": "Where to register a business in South Dakota, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with South Dakota's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "South Dakota: business registration",
            "url": "https://sdsos.gov/business-services/corporations/default.aspx"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "South Dakota Department of Revenue handles state taxes in South Dakota, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "South Dakota Department of Revenue",
            "url": "https://dor.sd.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "South Dakota: business registration",
          "url": "https://sdsos.gov/business-services/corporations/default.aspx"
        },
        {
          "title": "South Dakota Department of Revenue",
          "url": "https://dor.sd.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "tennessee-business",
      "revision": 1,
      "topic": "business",
      "region": "TN",
      "title": "Starting a business in Tennessee",
      "summary": "Where to register a business in Tennessee, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Tennessee's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Tennessee: business registration",
            "url": "https://sos.tn.gov/businesses"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Tennessee Department of Revenue handles state taxes in Tennessee, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Tennessee Department of Revenue",
            "url": "https://www.tn.gov/revenue/"
          }
        }
      ],
      "sources": [
        {
          "title": "Tennessee: business registration",
          "url": "https://sos.tn.gov/businesses"
        },
        {
          "title": "Tennessee Department of Revenue",
          "url": "https://www.tn.gov/revenue/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "texas-business",
      "revision": 1,
      "topic": "business",
      "region": "TX",
      "title": "Starting a business in Texas",
      "summary": "Where to register a business in Texas, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Texas's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Texas: business registration",
            "url": "https://www.sos.texas.gov/business/start-a-texas-business"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Texas Comptroller of Public Accounts handles state taxes in Texas, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Texas Comptroller of Public Accounts",
            "url": "https://comptroller.texas.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Texas: business registration",
          "url": "https://www.sos.texas.gov/business/start-a-texas-business"
        },
        {
          "title": "Texas Comptroller of Public Accounts",
          "url": "https://comptroller.texas.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "utah-business",
      "revision": 1,
      "topic": "business",
      "region": "UT",
      "title": "Starting a business in Utah",
      "summary": "Where to register a business in Utah, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Utah's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Utah: business registration",
            "url": "https://commerce.utah.gov/corporations/"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Utah State Tax Commission handles state taxes in Utah, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Utah State Tax Commission",
            "url": "https://tax.utah.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Utah: business registration",
          "url": "https://commerce.utah.gov/corporations/"
        },
        {
          "title": "Utah State Tax Commission",
          "url": "https://tax.utah.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "vermont-business",
      "revision": 1,
      "topic": "business",
      "region": "VT",
      "title": "Starting a business in Vermont",
      "summary": "Where to register a business in Vermont, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Vermont's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Vermont: business registration",
            "url": "https://sos.vermont.gov/business-services/business-filings/domestic-formation"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Vermont Department of Taxes handles state taxes in Vermont, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Vermont Department of Taxes",
            "url": "https://tax.vermont.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Vermont: business registration",
          "url": "https://sos.vermont.gov/business-services/business-filings/domestic-formation"
        },
        {
          "title": "Vermont Department of Taxes",
          "url": "https://tax.vermont.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "virginia-business",
      "revision": 1,
      "topic": "business",
      "region": "VA",
      "title": "Starting a business in Virginia",
      "summary": "Where to register a business in Virginia, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Virginia's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Virginia: business registration",
            "url": "https://www.scc.virginia.gov/businesses/"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Virginia Department of Taxation handles state taxes in Virginia, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Virginia Department of Taxation",
            "url": "https://www.tax.virginia.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Virginia: business registration",
          "url": "https://www.scc.virginia.gov/businesses/"
        },
        {
          "title": "Virginia Department of Taxation",
          "url": "https://www.tax.virginia.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "washington-business",
      "revision": 1,
      "topic": "business",
      "region": "WA",
      "title": "Starting a business in Washington",
      "summary": "Where to register a business in Washington, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Washington's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Washington: business registration",
            "url": "https://www.sos.wa.gov/corporations-charities"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Washington Department of Revenue handles state taxes in Washington, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Washington Department of Revenue",
            "url": "https://dor.wa.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Washington: business registration",
          "url": "https://www.sos.wa.gov/corporations-charities"
        },
        {
          "title": "Washington Department of Revenue",
          "url": "https://dor.wa.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "west-virginia-business",
      "revision": 1,
      "topic": "business",
      "region": "WV",
      "title": "Starting a business in West Virginia",
      "summary": "Where to register a business in West Virginia, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with West Virginia's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "West Virginia: business registration",
            "url": "https://business4.wv.gov/startmybusiness/pages/register-your-business.aspx"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "West Virginia Tax Division handles state taxes in West Virginia, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "West Virginia Tax Division",
            "url": "https://tax.wv.gov/Pages/default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "West Virginia: business registration",
          "url": "https://business4.wv.gov/startmybusiness/pages/register-your-business.aspx"
        },
        {
          "title": "West Virginia Tax Division",
          "url": "https://tax.wv.gov/Pages/default.aspx"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "wisconsin-business",
      "revision": 1,
      "topic": "business",
      "region": "WI",
      "title": "Starting a business in Wisconsin",
      "summary": "Where to register a business in Wisconsin, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Wisconsin's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Wisconsin: business registration",
            "url": "https://dfi.wi.gov/"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "State of Wisconsin Department of Revenue handles state taxes in Wisconsin, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "State of Wisconsin Department of Revenue",
            "url": "https://www.revenue.wi.gov/Pages/home.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Wisconsin: business registration",
          "url": "https://dfi.wi.gov/"
        },
        {
          "title": "State of Wisconsin Department of Revenue",
          "url": "https://www.revenue.wi.gov/Pages/home.aspx"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "wyoming-business",
      "revision": 1,
      "topic": "business",
      "region": "WY",
      "title": "Starting a business in Wyoming",
      "summary": "Where to register a business in Wyoming, and its state tax agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "register-business",
          "title": "Register your business",
          "text": "Register a company or a business name with Wyoming's business registration office, as listed by the National Association of Secretaries of State.",
          "link": {
            "title": "Wyoming: business registration",
            "url": "https://sos.wyo.gov/Business/Default.aspx"
          }
        },
        {
          "id": "state-taxes",
          "title": "State taxes",
          "text": "Wyoming Department of Revenue handles state taxes in Wyoming, as listed by the Federation of Tax Administrators. Ask it which taxes your business must register for.",
          "link": {
            "title": "Wyoming Department of Revenue",
            "url": "https://revenue.wyo.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Wyoming: business registration",
          "url": "https://sos.wyo.gov/Business/Default.aspx"
        },
        {
          "title": "Wyoming Department of Revenue",
          "url": "https://revenue.wyo.gov/"
        },
        {
          "title": "National Association of Secretaries of State: Business Registration",
          "url": "https://www.nass.org/business-services/corporate-registration"
        },
        {
          "title": "Federation of Tax Administrators: State Tax Agencies",
          "url": "https://taxadmin.org/fta-members/"
        }
      ]
    },
    {
      "key": "find-your-people",
      "revision": 1,
      "topic": "hobbies",
      "region": "US",
      "title": "Find people who do it",
      "summary": "Clubs, leagues, classes and events, for fun or for competing.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "national-governing-bodies",
          "title": "Your sport's national body",
          "text": "Each Olympic and Paralympic sport in the U.S. has a national governing body in charge of training, competition and development, such as USA Swimming or USA Basketball. Their sites are a good place to look for clubs and competitions. The U.S. Olympic & Paralympic Committee keeps the list.",
          "link": {
            "title": "USOPC: National Governing Bodies & USOPC Managed Sports",
            "url": "https://www.usopc.org/NGB-IMS"
          },
          "fallback": "If the link doesn't open, search for USA and the name of your sport."
        },
        {
          "id": "parks-and-recreation",
          "title": "Parks and recreation near you",
          "text": "City and county parks and recreation departments often run leagues, classes and events for adults and young people. Search for your city or county with the words parks and recreation."
        },
        {
          "id": "public-library",
          "title": "Your public library",
          "text": "Libraries often host free clubs, classes and events for hobbies such as games, crafts, writing and music. Ask at the desk or look at your library's events page."
        },
        {
          "id": "special-olympics",
          "title": "Special Olympics",
          "text": "Year-round sports training and competition for people with intellectual disabilities, with a finder for your local program.",
          "link": {
            "title": "Special Olympics: Find Special Olympics near you",
            "url": "https://www.specialolympics.org/programs"
          },
          "fallback": "If the link doesn't open, search for Special Olympics with your state."
        },
        {
          "id": "four-h",
          "title": "4-H, for young people",
          "text": "Clubs and activities for young people, run through each county's Extension office. Find yours by state and county.",
          "link": {
            "title": "4-H: Find your local 4-H",
            "url": "https://4-h.org/about/find/"
          },
          "fallback": "If the link doesn't open, search for 4-H with your county."
        }
      ],
      "sources": [
        {
          "title": "USOPC: National Governing Bodies & USOPC Managed Sports",
          "url": "https://www.usopc.org/NGB-IMS"
        },
        {
          "title": "Special Olympics: Find Special Olympics near you",
          "url": "https://www.specialolympics.org/programs"
        },
        {
          "title": "4-H: Find your local 4-H",
          "url": "https://4-h.org/about/find/"
        }
      ]
    },
    {
      "key": "florida-hobbies",
      "revision": 1,
      "topic": "hobbies",
      "region": "FL",
      "title": "Sports and the arts in Florida",
      "summary": "Statewide events and the state's arts office.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "sunshine-state-games",
          "title": "Sunshine State Games",
          "text": "Florida's amateur Olympic-style sports events, run by the Florida Sports Foundation, in sports such as archery, swimming and table tennis.",
          "link": {
            "title": "Sunshine State Games",
            "url": "https://www.sunshinestategames.com/"
          },
          "fallback": "If the link doesn't open, search for Sunshine State Games Florida."
        },
        {
          "id": "florida-arts",
          "title": "Florida Division of Arts and Culture",
          "text": "The state's arts office: grants, arts education and news about arts and culture around Florida.",
          "link": {
            "title": "Florida Department of State: Division of Arts and Culture",
            "url": "https://dos.fl.gov/cultural/"
          },
          "fallback": "If the link doesn't open, search for Florida Division of Arts and Culture."
        }
      ],
      "sources": [
        {
          "title": "Sunshine State Games",
          "url": "https://www.sunshinestategames.com/"
        },
        {
          "title": "Florida Department of State: Division of Arts and Culture",
          "url": "https://dos.fl.gov/cultural/"
        }
      ]
    },
    {
      "key": "alabama-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "AL",
      "title": "The arts in Alabama",
      "summary": "Alabama's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Alabama State Council on the Arts",
          "text": "Alabama State Council on the Arts is Alabama's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Alabama State Council on the Arts",
            "url": "https://arts.alabama.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Alabama State Council on the Arts",
          "url": "https://arts.alabama.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "alaska-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "AK",
      "title": "The arts in Alaska",
      "summary": "Alaska's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Alaska State Council on the Arts",
          "text": "Alaska State Council on the Arts is Alaska's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Alaska State Council on the Arts",
            "url": "https://arts.alaska.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Alaska State Council on the Arts",
          "url": "https://arts.alaska.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "arizona-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "AZ",
      "title": "The arts in Arizona",
      "summary": "Arizona's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Arizona Commission on the Arts",
          "text": "Arizona Commission on the Arts is Arizona's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Arizona Commission on the Arts",
            "url": "https://azarts.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Arizona Commission on the Arts",
          "url": "https://azarts.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "arkansas-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "AR",
      "title": "The arts in Arkansas",
      "summary": "Arkansas's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Arkansas Arts Council",
          "text": "Arkansas Arts Council is Arkansas's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Arkansas Arts Council",
            "url": "https://www.arkansasheritage.com/arkansas-art-council/aac-home"
          }
        }
      ],
      "sources": [
        {
          "title": "Arkansas Arts Council",
          "url": "https://www.arkansasheritage.com/arkansas-art-council/aac-home"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "california-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "CA",
      "title": "The arts in California",
      "summary": "California's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "California Arts Council",
          "text": "California Arts Council is California's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "California Arts Council",
            "url": "https://arts.ca.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "California Arts Council",
          "url": "https://arts.ca.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "colorado-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "CO",
      "title": "The arts in Colorado",
      "summary": "Colorado's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Colorado Creative Industries",
          "text": "Colorado Creative Industries is Colorado's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Colorado Creative Industries",
            "url": "https://oedit.colorado.gov/colorado-creative-industries"
          }
        }
      ],
      "sources": [
        {
          "title": "Colorado Creative Industries",
          "url": "https://oedit.colorado.gov/colorado-creative-industries"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "connecticut-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "CT",
      "title": "The arts in Connecticut",
      "summary": "Connecticut's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Connecticut Office of the Arts",
          "text": "Connecticut Office of the Arts is Connecticut's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Connecticut Office of the Arts",
            "url": "https://portal.ct.gov/decdartsportal?language=en_US"
          }
        }
      ],
      "sources": [
        {
          "title": "Connecticut Office of the Arts",
          "url": "https://portal.ct.gov/decdartsportal?language=en_US"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "delaware-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "DE",
      "title": "The arts in Delaware",
      "summary": "Delaware's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Delaware Division of the Arts",
          "text": "Delaware Division of the Arts is Delaware's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Delaware Division of the Arts",
            "url": "https://arts.delaware.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Delaware Division of the Arts",
          "url": "https://arts.delaware.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "district-of-columbia-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "DC",
      "title": "The arts in the District of Columbia",
      "summary": "The District of Columbia's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "DC Commission on the Arts and Humanities",
          "text": "DC Commission on the Arts and Humanities is the District of Columbia's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "DC Commission on the Arts and Humanities",
            "url": "https://dcarts.dc.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "DC Commission on the Arts and Humanities",
          "url": "https://dcarts.dc.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "georgia-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "GA",
      "title": "The arts in Georgia",
      "summary": "Georgia's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Georgia Council for the Arts",
          "text": "Georgia Council for the Arts is Georgia's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Georgia Council for the Arts",
            "url": "https://georgia.org/industries/arts"
          }
        }
      ],
      "sources": [
        {
          "title": "Georgia Council for the Arts",
          "url": "https://georgia.org/industries/arts"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "hawaii-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "HI",
      "title": "The arts in Hawaii",
      "summary": "Hawaii's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Hawai'i State Foundation on Culture and the Arts",
          "text": "Hawai'i State Foundation on Culture and the Arts is Hawaii's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Hawai'i State Foundation on Culture and the Arts",
            "url": "https://sfca.hawaii.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Hawai'i State Foundation on Culture and the Arts",
          "url": "https://sfca.hawaii.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "idaho-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "ID",
      "title": "The arts in Idaho",
      "summary": "Idaho's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Idaho Commission on the Arts",
          "text": "Idaho Commission on the Arts is Idaho's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Idaho Commission on the Arts",
            "url": "https://arts.idaho.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Idaho Commission on the Arts",
          "url": "https://arts.idaho.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "illinois-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "IL",
      "title": "The arts in Illinois",
      "summary": "Illinois's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Illinois Arts Council",
          "text": "Illinois Arts Council is Illinois's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Illinois Arts Council",
            "url": "https://arts.illinois.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Illinois Arts Council",
          "url": "https://arts.illinois.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "indiana-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "IN",
      "title": "The arts in Indiana",
      "summary": "Indiana's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Indiana Arts Commission",
          "text": "Indiana Arts Commission is Indiana's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Indiana Arts Commission",
            "url": "https://www.in.gov/arts/"
          }
        }
      ],
      "sources": [
        {
          "title": "Indiana Arts Commission",
          "url": "https://www.in.gov/arts/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "iowa-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "IA",
      "title": "The arts in Iowa",
      "summary": "Iowa's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Iowa Arts Council",
          "text": "Iowa Arts Council is Iowa's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Iowa Arts Council",
            "url": "https://opportunityiowa.gov/community/arts-culture"
          }
        }
      ],
      "sources": [
        {
          "title": "Iowa Arts Council",
          "url": "https://opportunityiowa.gov/community/arts-culture"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "kansas-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "KS",
      "title": "The arts in Kansas",
      "summary": "Kansas's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Kansas Arts Commission",
          "text": "Kansas Arts Commission is Kansas's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Kansas Arts Commission",
            "url": "https://www.kansascommerce.gov/program/kansas-creative-arts-and-industries-commission-kcaic/"
          }
        }
      ],
      "sources": [
        {
          "title": "Kansas Arts Commission",
          "url": "https://www.kansascommerce.gov/program/kansas-creative-arts-and-industries-commission-kcaic/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "kentucky-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "KY",
      "title": "The arts in Kentucky",
      "summary": "Kentucky's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Kentucky Arts Council",
          "text": "Kentucky Arts Council is Kentucky's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Kentucky Arts Council",
            "url": "https://artscouncil.ky.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Kentucky Arts Council",
          "url": "https://artscouncil.ky.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "louisiana-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "LA",
      "title": "The arts in Louisiana",
      "summary": "Louisiana's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Louisiana Division of the Arts",
          "text": "Louisiana Division of the Arts is Louisiana's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Louisiana Division of the Arts",
            "url": "https://www.crt.state.la.us/cultural-development/arts/index"
          }
        }
      ],
      "sources": [
        {
          "title": "Louisiana Division of the Arts",
          "url": "https://www.crt.state.la.us/cultural-development/arts/index"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "maine-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "ME",
      "title": "The arts in Maine",
      "summary": "Maine's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Maine Arts Commission",
          "text": "Maine Arts Commission is Maine's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Maine Arts Commission",
            "url": "https://mainearts.maine.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Maine Arts Commission",
          "url": "https://mainearts.maine.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "maryland-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "MD",
      "title": "The arts in Maryland",
      "summary": "Maryland's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Maryland State Arts Council",
          "text": "Maryland State Arts Council is Maryland's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Maryland State Arts Council",
            "url": "https://msac.org/"
          }
        }
      ],
      "sources": [
        {
          "title": "Maryland State Arts Council",
          "url": "https://msac.org/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "massachusetts-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "MA",
      "title": "The arts in Massachusetts",
      "summary": "Massachusetts's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Massachusetts Cultural Council",
          "text": "Massachusetts Cultural Council is Massachusetts's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Massachusetts Cultural Council",
            "url": "https://massculturalcouncil.org/"
          }
        }
      ],
      "sources": [
        {
          "title": "Massachusetts Cultural Council",
          "url": "https://massculturalcouncil.org/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "michigan-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "MI",
      "title": "The arts in Michigan",
      "summary": "Michigan's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Michigan Arts and Culture Council",
          "text": "Michigan Arts and Culture Council is Michigan's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Michigan Arts and Culture Council",
            "url": "https://www.michiganbusiness.org/arts/"
          }
        }
      ],
      "sources": [
        {
          "title": "Michigan Arts and Culture Council",
          "url": "https://www.michiganbusiness.org/arts/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "minnesota-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "MN",
      "title": "The arts in Minnesota",
      "summary": "Minnesota's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Minnesota State Arts Board",
          "text": "Minnesota State Arts Board is Minnesota's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Minnesota State Arts Board",
            "url": "https://www.arts.state.mn.us/"
          }
        }
      ],
      "sources": [
        {
          "title": "Minnesota State Arts Board",
          "url": "https://www.arts.state.mn.us/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "mississippi-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "MS",
      "title": "The arts in Mississippi",
      "summary": "Mississippi's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Mississippi Arts Commission",
          "text": "Mississippi Arts Commission is Mississippi's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Mississippi Arts Commission",
            "url": "https://arts.ms.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Mississippi Arts Commission",
          "url": "https://arts.ms.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "missouri-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "MO",
      "title": "The arts in Missouri",
      "summary": "Missouri's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Missouri Arts Council",
          "text": "Missouri Arts Council is Missouri's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Missouri Arts Council",
            "url": "https://missouriartscouncil.org/"
          }
        }
      ],
      "sources": [
        {
          "title": "Missouri Arts Council",
          "url": "https://missouriartscouncil.org/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "montana-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "MT",
      "title": "The arts in Montana",
      "summary": "Montana's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Montana Arts Council",
          "text": "Montana Arts Council is Montana's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Montana Arts Council",
            "url": "https://art.mt.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Montana Arts Council",
          "url": "https://art.mt.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "nebraska-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "NE",
      "title": "The arts in Nebraska",
      "summary": "Nebraska's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Nebraska Arts Council",
          "text": "Nebraska Arts Council is Nebraska's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Nebraska Arts Council",
            "url": "https://www.artscouncil.nebraska.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Nebraska Arts Council",
          "url": "https://www.artscouncil.nebraska.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "nevada-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "NV",
      "title": "The arts in Nevada",
      "summary": "Nevada's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Nevada Arts Council",
          "text": "Nevada Arts Council is Nevada's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Nevada Arts Council",
            "url": "https://www.nvartscouncil.org/"
          }
        }
      ],
      "sources": [
        {
          "title": "Nevada Arts Council",
          "url": "https://www.nvartscouncil.org/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "new-hampshire-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "NH",
      "title": "The arts in New Hampshire",
      "summary": "New Hampshire's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "New Hampshire State Council on the Arts",
          "text": "New Hampshire State Council on the Arts is New Hampshire's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "New Hampshire State Council on the Arts",
            "url": "https://www.nharts.dncr.nh.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "New Hampshire State Council on the Arts",
          "url": "https://www.nharts.dncr.nh.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "new-jersey-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "NJ",
      "title": "The arts in New Jersey",
      "summary": "New Jersey's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "New Jersey State Council on the Arts",
          "text": "New Jersey State Council on the Arts is New Jersey's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "New Jersey State Council on the Arts",
            "url": "https://www.nj.gov/state/njsca/index.shtml"
          }
        }
      ],
      "sources": [
        {
          "title": "New Jersey State Council on the Arts",
          "url": "https://www.nj.gov/state/njsca/index.shtml"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "new-mexico-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "NM",
      "title": "The arts in New Mexico",
      "summary": "New Mexico's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "New Mexico Arts",
          "text": "New Mexico Arts is New Mexico's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "New Mexico Arts",
            "url": "https://www.nmad.dca.nm.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "New Mexico Arts",
          "url": "https://www.nmad.dca.nm.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "new-york-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "NY",
      "title": "The arts in New York",
      "summary": "New York's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "New York State Council on the Arts",
          "text": "New York State Council on the Arts is New York's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "New York State Council on the Arts",
            "url": "https://arts.ny.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "New York State Council on the Arts",
          "url": "https://arts.ny.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "north-carolina-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "NC",
      "title": "The arts in North Carolina",
      "summary": "North Carolina's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "North Carolina Arts Council",
          "text": "North Carolina Arts Council is North Carolina's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "North Carolina Arts Council",
            "url": "https://www.ncarts.org"
          }
        }
      ],
      "sources": [
        {
          "title": "North Carolina Arts Council",
          "url": "https://www.ncarts.org"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "north-dakota-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "ND",
      "title": "The arts in North Dakota",
      "summary": "North Dakota's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "North Dakota Council on the Arts",
          "text": "North Dakota Council on the Arts is North Dakota's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "North Dakota Council on the Arts",
            "url": "https://www.arts.nd.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "North Dakota Council on the Arts",
          "url": "https://www.arts.nd.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "ohio-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "OH",
      "title": "The arts in Ohio",
      "summary": "Ohio's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Ohio Arts Council",
          "text": "Ohio Arts Council is Ohio's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Ohio Arts Council",
            "url": "https://oac.ohio.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Ohio Arts Council",
          "url": "https://oac.ohio.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "oklahoma-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "OK",
      "title": "The arts in Oklahoma",
      "summary": "Oklahoma's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Oklahoma Arts Council",
          "text": "Oklahoma Arts Council is Oklahoma's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Oklahoma Arts Council",
            "url": "https://oklahoma.gov/arts.html"
          }
        }
      ],
      "sources": [
        {
          "title": "Oklahoma Arts Council",
          "url": "https://oklahoma.gov/arts.html"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "oregon-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "OR",
      "title": "The arts in Oregon",
      "summary": "Oregon's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Oregon Arts Commission",
          "text": "Oregon Arts Commission is Oregon's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Oregon Arts Commission",
            "url": "https://www.oregon.gov/biz/aboutus/artscommission/Pages/default.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Oregon Arts Commission",
          "url": "https://www.oregon.gov/biz/aboutus/artscommission/Pages/default.aspx"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "pennsylvania-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "PA",
      "title": "The arts in Pennsylvania",
      "summary": "Pennsylvania's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Pennsylvania Creative Industries",
          "text": "Pennsylvania Creative Industries is Pennsylvania's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Pennsylvania Creative Industries",
            "url": "https://www.pa.gov/agencies/coa"
          }
        }
      ],
      "sources": [
        {
          "title": "Pennsylvania Creative Industries",
          "url": "https://www.pa.gov/agencies/coa"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "rhode-island-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "RI",
      "title": "The arts in Rhode Island",
      "summary": "Rhode Island's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Rhode Island State Council on the Arts",
          "text": "Rhode Island State Council on the Arts is Rhode Island's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Rhode Island State Council on the Arts",
            "url": "https://arts.ri.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Rhode Island State Council on the Arts",
          "url": "https://arts.ri.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "south-carolina-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "SC",
      "title": "The arts in South Carolina",
      "summary": "South Carolina's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "South Carolina Arts Commission",
          "text": "South Carolina Arts Commission is South Carolina's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "South Carolina Arts Commission",
            "url": "https://www.southcarolinaarts.com/"
          }
        }
      ],
      "sources": [
        {
          "title": "South Carolina Arts Commission",
          "url": "https://www.southcarolinaarts.com/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "south-dakota-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "SD",
      "title": "The arts in South Dakota",
      "summary": "South Dakota's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "South Dakota Arts Council",
          "text": "South Dakota Arts Council is South Dakota's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "South Dakota Arts Council",
            "url": "https://www.sd.gov/sdac"
          }
        }
      ],
      "sources": [
        {
          "title": "South Dakota Arts Council",
          "url": "https://www.sd.gov/sdac"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "tennessee-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "TN",
      "title": "The arts in Tennessee",
      "summary": "Tennessee's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Tennessee Arts Commission",
          "text": "Tennessee Arts Commission is Tennessee's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Tennessee Arts Commission",
            "url": "https://tnartscommission.org/"
          }
        }
      ],
      "sources": [
        {
          "title": "Tennessee Arts Commission",
          "url": "https://tnartscommission.org/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "texas-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "TX",
      "title": "The arts in Texas",
      "summary": "Texas's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Texas Commission on the Arts",
          "text": "Texas Commission on the Arts is Texas's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Texas Commission on the Arts",
            "url": "https://www.arts.texas.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Texas Commission on the Arts",
          "url": "https://www.arts.texas.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "utah-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "UT",
      "title": "The arts in Utah",
      "summary": "Utah's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Utah Division of Arts & Museums",
          "text": "Utah Division of Arts & Museums is Utah's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Utah Division of Arts & Museums",
            "url": "https://artsandmuseums.utah.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Utah Division of Arts & Museums",
          "url": "https://artsandmuseums.utah.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "vermont-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "VT",
      "title": "The arts in Vermont",
      "summary": "Vermont's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Vermont Arts Council",
          "text": "Vermont Arts Council is Vermont's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Vermont Arts Council",
            "url": "https://www.vermontartscouncil.org/"
          }
        }
      ],
      "sources": [
        {
          "title": "Vermont Arts Council",
          "url": "https://www.vermontartscouncil.org/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "virginia-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "VA",
      "title": "The arts in Virginia",
      "summary": "Virginia's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Virginia Commission for the Arts",
          "text": "Virginia Commission for the Arts is Virginia's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Virginia Commission for the Arts",
            "url": "https://vca.virginia.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Virginia Commission for the Arts",
          "url": "https://vca.virginia.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "washington-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "WA",
      "title": "The arts in Washington",
      "summary": "Washington's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Washington State Arts Commission",
          "text": "Washington State Arts Commission is Washington's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Washington State Arts Commission",
            "url": "https://www.arts.wa.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "Washington State Arts Commission",
          "url": "https://www.arts.wa.gov/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "west-virginia-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "WV",
      "title": "The arts in West Virginia",
      "summary": "West Virginia's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "West Virginia State Arts Office",
          "text": "West Virginia State Arts Office is West Virginia's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "West Virginia State Arts Office",
            "url": "https://wvculture.org/"
          }
        }
      ],
      "sources": [
        {
          "title": "West Virginia State Arts Office",
          "url": "https://wvculture.org/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "wisconsin-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "WI",
      "title": "The arts in Wisconsin",
      "summary": "Wisconsin's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Wisconsin Arts Board",
          "text": "Wisconsin Arts Board is Wisconsin's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Wisconsin Arts Board",
            "url": "https://artsboard.wisconsin.gov/Pages/home.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Wisconsin Arts Board",
          "url": "https://artsboard.wisconsin.gov/Pages/home.aspx"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    },
    {
      "key": "wyoming-arts",
      "revision": 1,
      "topic": "hobbies",
      "region": "WY",
      "title": "The arts in Wyoming",
      "summary": "Wyoming's state arts agency.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "state-arts-agency",
          "title": "Wyoming Arts Council",
          "text": "Wyoming Arts Council is Wyoming's state arts agency, as listed by the National Assembly of State Arts Agencies. Its site shows its programs and grants.",
          "link": {
            "title": "Wyoming Arts Council",
            "url": "https://wyoarts.state.wy.us/"
          }
        }
      ],
      "sources": [
        {
          "title": "Wyoming Arts Council",
          "url": "https://wyoarts.state.wy.us/"
        },
        {
          "title": "National Assembly of State Arts Agencies: Directory",
          "url": "https://www.nasaa-arts.org/state-arts-agencies/saa-directory/"
        }
      ]
    }
  ]
}
$manifest$::jsonb);
