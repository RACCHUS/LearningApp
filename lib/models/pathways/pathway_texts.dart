/// Learner-facing words for the pathway catalogue (next steps plan §4,
/// NS-5 onward). Kept in one place so the owner can approve them together.
abstract final class PathwayTexts {
  // Paying for school (NS-6). The facts themselves are in
  // content/pathways/pathway_directory.json.
  static const payingTitle = 'Paying for school';
  static const payingEntrySubtitle = 'Federal and Florida aid, the FAFSA, free places to look and how to spot aid scams.';
  static const payingIntro =
      'Public aid only: federal grants, work-study and loans, the FAFSA and Florida\'s own programs. '
      'Each fact links to its official page. LearningApp does not list private scholarships or say who qualifies.';
  // Every state's own offices (content.state_directory). Learner-facing:
  // owner approval before the switch is turned on.
  static const payingEntrySubtitleStates =
      'Federal and state aid, the FAFSA, free places to look and how to spot aid scams.';
  static const payingIntroStates =
      'Public aid only: federal grants, work-study and loans, the FAFSA and your state\'s own programs. '
      'Each fact links to its official page. LearningApp does not list private scholarships or say who qualifies.';
  static const yourStateLabel = 'Your state';
  static const stateNone = 'Not chosen';
  static const stateNote = "Pick your state to see its own offices. Your choice stays on this device.";

  static const directoryFailed = "This list couldn't load. Try again later.";
  static const directoryEmpty = 'Nothing is listed here yet.';
  static const officialPage = 'Official page';
  static const linkCopied = "The page couldn't open, so its address was copied.";

  // Training & apprenticeships (next steps plan NS-7). Learner-facing:
  // owner approval before content.pathway_directory is turned on.
  static const trainingTitle = 'Training & apprenticeships';
  static const trainingEntrySubtitle = 'Apprenticeships, training and free local help';
  static const trainingIntro =
      'Official places to find training, apprenticeships and job help. Each one is free. '
      'LearningApp does not rank them or say who qualifies.';
  static const trainingHereTitle = 'Training, certifications and licenses';
  static const trainingHereNote =
      'Official lists for this job from CareerOneStop, shown on O*NET OnLine. LearningApp has not '
      'checked what each license or certification needs: the agency or organization that issues it decides.';
  static const trainingStateLabel = 'State';
  static String trainingProgramsIn(String state) => 'Training programs in $state';
  static String licensesIn(String state) => 'Licenses in $state';
  static const certificationsLink = 'Certifications for this job';
  static const trainingOverviewLink = 'Training and apprenticeship titles for this job';
  static const trainingMoreLink = 'Apprenticeships and local help';
  static const trainingCredit = 'Lists: CareerOneStop (U.S. Department of Labor), via O*NET OnLine';

  // Schools & programs (NS-5, College Scorecard).
  static const schoolsTitle = 'Schools & programs';
  static const schoolsEntrySubtitle =
      'Programs at US colleges and training schools, with cost, finish rate and typical pay after.';
  static const schoolsIntro =
      'Search by school or field of study, or pick a state. Programs are sorted by school name: '
      'this list does not rank schools.';
  static const schoolsSearch = 'School or field of study';
  static const schoolsNeedSearch = 'Type at least 2 letters or pick a state.';
  static const leadHereTitle = 'Programs that lead here';
  static const leadHereNote =
      'These programs teach this field. Federal data links the field to this job. '
      'It is not a guarantee of the job.';
  static const leadHereNone = 'College Scorecard lists no programs for the fields linked to this job.';
  static const fieldsLabel = 'Fields of study';
  static const allStates = 'All states';
  static const stateLabel = 'State';
  static const credentialLabel = 'Credential';
  static const anyCredential = 'Any credential';
  static const noPrograms = 'No programs match.';
  static const loadFailed = "Programs couldn't load. Try again later.";
  static const showMore = 'Show more';
  static String count(int shown, int total) => 'Showing $shown of ${_whole(total)} programs';

  static const credit = 'Data: U.S. Department of Education, College Scorecard';
  static String release(String label) => 'From College Scorecard, $label.';
  static const wholeSchool = 'Cost and finish rate are for the whole school, not just this program.';
  static const notPublished = 'not published';
  static const notPublishedNote =
      '"Not published" means College Scorecard leaves it out, usually because too few students '
      'were counted.';

  static const cost = 'Yearly cost';
  static const netPrice = 'Average yearly cost after grants';
  static const finishRate = 'Finished within 1.5 times the usual time';
  static const debt = 'Typical debt at graduation';
  static const earnings1 = 'Typical pay 1 year after';
  static const earnings5 = 'Typical pay 5 years after';
  static const onlineOnly = 'Online only';
  static const website = 'School website';
  static const websiteCopied = "The website couldn't open, so its address was copied.";

  static const control = {
    1: 'Public',
    2: 'Private nonprofit',
    3: 'Private for-profit',
  };

  static const credentials = {
    1: 'Certificate or diploma (undergraduate)',
    2: "Associate's degree",
    3: "Bachelor's degree",
    4: 'Post-baccalaureate certificate',
    5: "Master's degree",
    6: 'Doctoral degree',
    7: 'First professional degree',
    8: 'Graduate certificate',
  };

  static String money(int? dollars) {
    if (dollars == null) return notPublished;
    final sign = dollars < 0 ? '-' : '';
    return '$sign\$${_whole(dollars.abs())}';
  }

  static String percent(double? rate) => rate == null ? notPublished : '${(rate * 100).round()}%';

  static String _whole(int n) {
    final s = n.toString();
    final out = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
      out.write(s[i]);
    }
    return out.toString();
  }

  /// US states, DC and territories College Scorecard covers, by code.
  static const states = {
    'AL': 'Alabama', 'AK': 'Alaska', 'AZ': 'Arizona', 'AR': 'Arkansas', 'CA': 'California',
    'CO': 'Colorado', 'CT': 'Connecticut', 'DE': 'Delaware', 'DC': 'District of Columbia',
    'FL': 'Florida', 'GA': 'Georgia', 'HI': 'Hawaii', 'ID': 'Idaho', 'IL': 'Illinois',
    'IN': 'Indiana', 'IA': 'Iowa', 'KS': 'Kansas', 'KY': 'Kentucky', 'LA': 'Louisiana',
    'ME': 'Maine', 'MD': 'Maryland', 'MA': 'Massachusetts', 'MI': 'Michigan', 'MN': 'Minnesota',
    'MS': 'Mississippi', 'MO': 'Missouri', 'MT': 'Montana', 'NE': 'Nebraska', 'NV': 'Nevada',
    'NH': 'New Hampshire', 'NJ': 'New Jersey', 'NM': 'New Mexico', 'NY': 'New York',
    'NC': 'North Carolina', 'ND': 'North Dakota', 'OH': 'Ohio', 'OK': 'Oklahoma', 'OR': 'Oregon',
    'PA': 'Pennsylvania', 'RI': 'Rhode Island', 'SC': 'South Carolina', 'SD': 'South Dakota',
    'TN': 'Tennessee', 'TX': 'Texas', 'UT': 'Utah', 'VT': 'Vermont', 'VA': 'Virginia',
    'WA': 'Washington', 'WV': 'West Virginia', 'WI': 'Wisconsin', 'WY': 'Wyoming',
    'AS': 'American Samoa', 'FM': 'Micronesia', 'GU': 'Guam', 'MH': 'Marshall Islands',
    'MP': 'Northern Mariana Islands', 'PR': 'Puerto Rico', 'PW': 'Palau', 'VI': 'US Virgin Islands',
  };

  /// The states the pathway directory has sections for: the 50 states and DC.
  static final Set<String> directoryStates = {
    for (final code in states.keys)
      if (!const {'AS', 'FM', 'GU', 'MH', 'MP', 'PR', 'PW', 'VI'}.contains(code)) code,
  };
}
