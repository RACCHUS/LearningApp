-- Next steps plan NS-7 (LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md §4.4–§4.5):
-- Training & apprenticeships. Publishes the pathway directory again with two new `training`
-- sections (official finders, apprenticeship offices, American Job Centers; Florida's
-- apprenticeship agency and career centers). The paying sections are unchanged, so
-- public.publish_pathway_directory skips them. Behind content.pathway_directory (off).
--
-- The occupation page's training, certification and license links are built on the device
-- from the occupation code (O*NET OnLine pages, which show CareerOneStop's lists); nothing
-- is copied from CareerOneStop. Its bulk downloads refuse automated access (HTTP 403,
-- checked 2026-12-08), so the American Job Center lookup links its official finder.
--
-- Content: content/pathways/pathway_directory.json (python tool/verify_content_freshness.py
-- checks that this copy matches it).

SELECT public.publish_pathway_directory($manifest$
{
  "schema_version": 1,
  "about": "Pathway directory (next steps plan NS-6 and NS-7): short, checked facts with official links. Learner-facing text: needs the owner's approval before the switch content.pathway_directory is turned on. Published by the migration that calls public.publish_pathway_directory with this exact JSON; validate with python tool/verify_content_freshness.py.",
  "check": {
    "checked_at": "2026-12-08",
    "checker_kind": "ai",
    "checker_label": "AI assistant",
    "method": "Each entry compared with the official page it links to on 2026-12-08 (studentaid.gov, the Florida Office of Student Financial Assistance fact sheets and handbook, the FTC, apprenticeship.gov, the Florida Department of Education's Office of Apprenticeship, CareerSource Florida and CareerOneStop)."
  },
  "sections": [
    {
      "key": "federal-aid",
      "revision": 1,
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
          }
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
      "revision": 1,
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
          }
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
          }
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
      "revision": 1,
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
    }
  ]
}
$manifest$::jsonb);
