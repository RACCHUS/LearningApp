# CLEP College Mathematics: draft blueprint (stage 1)

Status: **approved by the owner 2026-12-12 with the recommended changes** ("Approve with changes"; review questions below). The approved version, with each edit marked, is [blueprint.approved.yaml](blueprint.approved.yaml). Nothing here reaches learners yet. Written by Claude Opus 5.5 (`clep_blueprint` v1) on 2026-12-12 from the College Board's official outline ([exam page](https://clep.collegeboard.org/clep-exams/college-mathematics), retrieved 2026-12-11), batch `8f733bff`, cost $0.10.

**7 domains, 48 objectives.**

How to read it:
- **Weights** are the College Board's own.
- **Objectives** are Claude's proposal: what a learner must be able to do, in teaching order.
- **Covers** names the official topic lines each objective covers. Every line in a domain is covered by at least one objective, and the tool checked this.
- **Core** objectives carry many exam questions or are built on later; **recommended** ones are narrower.

## Algebra and Functions (20%)

Solve equations, linear inequalities and systems of linear equations; read, represent and evaluate functions; shift, reflect and check the symmetry of graphs; and model linear and exponential growth. Word problems run through every topic. Functions are limited to the types the exam lists: linear, polynomial, radical, exponential, logarithmic and piecewise defined. A built-in scientific (nongraphing) calculator is available, so graphical work means reading and sketching graphs, not using a graphing calculator.

Official topic lines:
- **F1** Solving equations, linear inequalities, and systems of linear equations by analytic and graphical methods
- **F2** Interpretation, representation, and evaluation of functions: numerical, graphical, symbolic, and descriptive methods
- **F3** Graphs of functions: translations, horizontal and vertical reflections, and symmetry about the x-axis, the y-axis, and the origin
- **F4** Linear and exponential growth
- **F5** Applications (word problems and real situations using this domain's topics)

1. **Solve linear equations and linear inequalities, both by algebra and from a graph** (core): Solve one-variable linear equations and inequalities step by step, and show inequality solutions on a number line. Also find a solution by reading where a graph crosses a line or lies above or below it, and set up and solve these from word problems. *Covers: F1, F5.*
2. **Solve a system of two linear equations by substitution, elimination or graphing** (core): Find the point where two lines meet using substitution, elimination or a graph, and tell when a system has one solution, no solution or infinitely many solutions. Write and solve systems from real situations, such as comparing two pricing plans. *Covers: F1, F5.*
3. **Evaluate a function given as a formula, table, graph or description** (core): Find outputs such as f(3) from a formula, a table, a graph or words, including piecewise-defined functions. Use the calculator to evaluate radical, exponential and logarithmic expressions. Explain what an input and output mean in a real situation. *Covers: F2, F5.*
4. **Move between a function's formula, table, graph and verbal description** (core): Given one form of a linear, polynomial, radical, exponential, logarithmic or piecewise function, choose the matching table, graph or description. Read key facts such as intercepts and where the function increases or decreases from the graph, and interpret them in context. *Covers: F2, F5.*
5. **Shift and reflect the graph of a function** (core): Describe and sketch how a graph changes under vertical and horizontal translations and under reflections across the x-axis or y-axis. Match the new equation, such as f(x - 2) + 3 or -f(x), to its graph, using the listed function types. *Covers: F3.*
6. **Decide whether a graph is symmetric about the x-axis, the y-axis or the origin** (recommended): Test a graph or equation for symmetry about the x-axis, the y-axis or the origin, both by looking at the graph and by substituting -x or -y. Use symmetry to find missing points or to rule out answer choices. *Covers: F3.*
7. **Model and compare linear growth and exponential growth** (core): Recognize linear change (adding the same amount each step) and exponential change (multiplying by the same factor each step) in tables, graphs, formulas and words. Write and use models for growth and decay, such as population or value over time, with the calculator. Compare which quantity becomes larger over time. *Covers: F4, F2, F5.*

> **Claude's note for the reviewer:** F1 says 'Solving equations' without naming a type, while it names inequalities and systems as linear. I scoped the equation objective to linear equations plus reading solutions from graphs. A reviewer should decide whether F1 also expects solving polynomial (for example quadratic), radical, exponential or logarithmic equations, given the function types in C5. If so, add a recommended objective after the function-representation objectives. F5 (Applications) is folded into the objectives it applies to rather than given its own objective.

## Counting and Probability (10%)

Count the outcomes of a situation and use those counts to find probabilities and expected values, both in routine exercises and in unfamiliar word problems, at the level of a college math course for non-math majors.

Official topic lines:
- **F1** Counting problems: the multiplication rule, combinations, and permutations
- **F2** Probability: union, intersection, independent events, mutually exclusive events, complementary events, conditional probabilities, and expected value
- **F3** Applications (word problems and real situations using this domain's topics)

1. **Count outcomes using the multiplication rule** (core): Find the total number of ways a sequence of choices can happen by multiplying the number of options at each step, such as outfits, license plates or menu choices. Use it in straightforward exercises and in word problems where you must decide what the steps are. *Covers: F1, F3.*
2. **Count arrangements with permutations and selections with combinations** (core): Decide whether order matters in a situation, then count with permutations (order matters) or combinations (order does not), including factorials and using the built-in TI-30XS calculator's nPr and nCr keys. The exam expects you to pick the right method in unfamiliar word problems, not just compute. *Covers: F1, F3.*
3. **Find basic probabilities and the probability of the complement** (core): Find the probability of an event as favorable outcomes over equally likely total outcomes, using lists or the counting methods learned earlier. Use the complement rule, P(not A) = 1 − P(A), especially for "at least one" problems. *Covers: F2, F3.*
4. **Find probabilities of unions and intersections, including mutually exclusive events** (core): Find P(A or B) with the addition rule and P(A and B) from tables, diagrams or counts. Recognize mutually exclusive events, which cannot both happen, so their union is simply the sum of their probabilities. *Covers: F2, F3.*
5. **Find conditional probabilities and decide whether events are independent** (core): Find the probability of an event given that another has happened, from a two-way table, a description or the formula P(A|B) = P(A and B)/P(B). Use the multiplication rule for independent events, and tell independent events apart from mutually exclusive ones in word problems. *Covers: F2, F3.*
6. **Calculate and interpret expected value** (recommended): Find the expected value of a game, bet or decision by multiplying each outcome's value by its probability and adding the results. Use it to judge whether a situation is fair or worth it in real-life word problems. *Covers: F2, F3.*

> **Claude's note for the reviewer:** F3 (Applications) is folded into every objective as word problems rather than given its own objective. The outline does not say whether probability with combinations (for example, drawing several cards) should be tested. Objective 3 assumes it is, since it joins F1 and F2. The C lines give no limit beyond the non-math-major college level (C4), so topics such as probability distributions beyond expected value, and Bayes' theorem by name, are left out.

## Data Analysis and Statistics (15%)

Read and make sense of data shown in tables and graphs, summarize data with the mean, median, mode and range, understand the ideas behind standard deviation and the normal distribution, and use these skills to answer questions about real situations. The exam's built-in scientific calculator can be used for the arithmetic.

Official topic lines:
- **F1** Data interpretation and representation: tables, bar graphs, line graphs, circle graphs, pie charts, scatterplots, and histograms
- **F2** Numerical summaries of data: mean (average), median, mode, and range
- **F3** Standard deviation and normal distribution (conceptual questions only)
- **F4** Applications (word problems and real situations using this domain's topics)

1. **Read values and find facts in tables, bar graphs and line graphs** (core): Pick out exact values, compare amounts, and find changes and trends over time from tables, bar graphs and line graphs. Questions may be direct look-ups or may ask you to combine several readings to answer a question about a real situation. *Covers: F1, F4.*
2. **Read circle graphs (pie charts) and turn their percents into amounts** (core): Read what share of the whole each part of a circle graph or pie chart shows, and use a total to find the actual amount for a part, or the reverse. Expect both simple readings and multi-step questions, such as comparing two parts or finding what share is missing. *Covers: F1, F4.*
3. **Read histograms and scatterplots to describe how data is spread and related** (core): Use a histogram to count how many values fall in each range and describe the shape of the data, and use a scatterplot to read points and tell whether two quantities rise together, move opposite ways, or show no clear pattern. Questions may also ask which graph type best fits a given set of data. *Covers: F1, F4.*
4. **Find the mean, median, mode and range of a data set** (core): Compute each summary from a list, a table or a graph of values, using the built-in calculator when it helps. The exam asks both direct calculations and reverse problems, such as finding a missing value that gives a stated mean. *Covers: F2, F1, F4.*
5. **Choose and compare summaries to describe data in real situations** (core): Explain which of the mean, median or mode describes a data set best, especially when there is an unusually large or small value, and predict how adding, removing or changing a value changes each summary. Questions often present an unfamiliar real situation and ask you to reason rather than just calculate. *Covers: F2, F4.*
6. **Explain what standard deviation measures and compare spread between data sets** (recommended): Understand that standard deviation measures how spread out values are from the mean, and judge which of two data sets or graphs has the larger spread without long calculations. The exam asks conceptual questions only on this topic, so the focus is meaning, not computing it by hand. *Covers: F3, F4.*
7. **Use the ideas of the normal distribution to describe data** (recommended): Recognize the bell-shaped normal curve, know that it is centered at the mean and spread by the standard deviation, and use the idea that most values lie within a few standard deviations of the mean to reason about a value's position. The exam asks conceptual questions only on this topic. *Covers: F3, F4.*

> **Claude's note for the reviewer:** F3 is limited to conceptual questions, so the standard deviation and normal distribution objectives avoid hand calculation; a reviewer should decide whether to name the 68-95-99.7 rule explicitly, since the outline does not name it. F1 lists 'circle graphs' and 'pie charts' separately though they are the same kind of graph; they are treated together. F4 is folded into each objective rather than given its own objective.

## Financial Mathematics (20%)

Use percents and interest formulas to solve everyday money problems, including price changes, taxes, profit and loss, loans and savings, and present and future value. Learners carry out routine calculations with the built-in scientific calculator and choose the right method for unfamiliar money situations.

Official topic lines:
- **F1** Percents, percent change, markups, discounts, taxes, profit, and loss
- **F2** Interest: simple, compound, continuous interest, effective interest rate, effective annual yield or annual percentage rate (APR)
- **F3** Present value and future value
- **F4** Applications (word problems and real situations using this domain's topics)

1. **Find percents of amounts and convert between percents, decimals and fractions** (core): Find a percent of a number, find what percent one number is of another, and find the whole when a part and percent are given. Expect both direct calculations and word problems where you must decide which of these three questions is being asked. *Covers: F1, F4.*
2. **Calculate percent increase and percent decrease** (core): Find the percent change between an old value and a new value, and find a new value after a given percent change. Includes repeated changes, such as a rise followed by a fall, and explaining why they do not cancel out. *Covers: F1, F4.*
3. **Work out prices with markups, discounts and sales tax** (core): Find selling prices after a markup, sale prices after one or more discounts, and totals with sales tax, and work backward to an original price or rate. Problems may combine several of these steps in a shopping or business setting. *Covers: F1, F4.*
4. **Find profit and loss as amounts and as percents** (recommended): Calculate profit or loss from cost and selling price, and express it as a percent of cost or of selling price. Expect to compare deals and decide which gives the greater profit or smaller loss. *Covers: F1, F4.*
5. **Calculate simple interest on loans and savings** (core): Use I = Prt to find interest, total amount, principal, rate or time, changing months or days into years when needed. Expect both direct use of the formula and word problems about borrowing or saving. *Covers: F2, F4.*
6. **Calculate compound and continuous interest** (core): Use the compound interest formula for yearly, quarterly, monthly or daily compounding, and the formula A = Pe^rt for continuous compounding, using the calculator's exponent and e keys. Compare how the number of compounding periods changes the final amount. *Covers: F2, F3, F4.*
7. **Find and compare effective annual rates and APR** (core): Convert a stated (nominal) rate with a given compounding into an effective annual rate or yield, and understand what an annual percentage rate (APR) reports. Use these rates to decide which loan or savings offer is better. *Covers: F2, F4.*
8. **Find present value and future value of money** (core): Find how much a single amount will grow to in the future, and how much must be put in now to reach a goal, using simple, compound or continuous interest. Expect to choose the right formula and solve for the unknown in real planning situations. *Covers: F3, F2, F4.*

> **Claude's note for the reviewer:** F3 (present value and future value) does not say whether it includes annuities or regular payment plans (such as loan payments or sinking funds). The objectives here cover single lump-sum amounts only; a reviewer should check against the publisher's sample questions whether annuity formulas are tested. F2 lists 'effective annual yield or annual percentage rate (APR)' together; the APR objective treats APR conceptually and in comparisons, without amortization schedules.

## Geometry (10%)

Solve problems about lines, triangles, quadrilaterals and circles. This covers angles made by parallel and perpendicular lines; perimeter, area, similarity and the Pythagorean theorem for triangles and quadrilaterals; and circumference, area, central and inscribed angles, and sectors of circles. Each skill is used both in routine problems and in unfamiliar word problems. The built-in TI-30XS calculator is available for square roots, pi and decimals.

Official topic lines:
- **F1** Properties of triangles and quadrilaterals: perimeter, area, similarity, and the Pythagorean theorem
- **F2** Parallel and perpendicular lines
- **F3** Properties of circles: circumference, area, central angles, inscribed angles, and sectors
- **F4** Applications (word problems and real situations using this domain's topics)

1. **Find unknown angles using parallel and perpendicular lines** (core): Use the angles formed when a line crosses two parallel lines (equal and supplementary pairs), and the right angles formed by perpendicular lines, to find missing angle measures. Also decide whether lines are parallel or perpendicular from given angles, both in simple diagrams and in unfamiliar figures or real layouts such as streets and frames. *Covers: F2, F4.*
2. **Find the perimeter and area of triangles and quadrilaterals** (core): Compute perimeter and area for triangles, rectangles, squares, parallelograms and trapezoids, and work backward from a given area or perimeter to a missing side. Apply these to real situations such as fencing, flooring or combined shapes, using the calculator where it helps. *Covers: F1, F4.*
3. **Use the Pythagorean theorem to find missing sides of right triangles** (core): Find a missing side of a right triangle with a² + b² = c², using the calculator for square roots, and tell whether three lengths form a right triangle. Use it in unfamiliar settings such as ladders, diagonals of rectangles, distances, or heights needed for an area. *Covers: F1, F2, F4.*
4. **Use similar triangles and quadrilaterals to find missing lengths** (core): Recognize similar figures from matching angles or proportional sides, set up and solve proportions to find unknown lengths, and see how perimeter and area change with the scale factor. Apply this to problems such as shadows, maps and scale drawings. *Covers: F1, F2, F4.*
5. **Find the circumference and area of a circle** (core): Use the radius or diameter to compute circumference and area with pi on the calculator, and work backward from a given circumference or area to the radius. Solve real problems such as wheels, round gardens or shapes made from circles and rectangles. *Covers: F3, F4.*
6. **Find central angles, inscribed angles and their arcs** (core): Use the facts that a central angle equals its arc and an inscribed angle is half its intercepted arc to find missing angle and arc measures. Handle both direct diagram questions and less familiar figures, such as an inscribed angle that stands on a diameter. *Covers: F3, F4.*
7. **Find the arc length and area of a sector** (recommended): Use the central angle as a fraction of 360 degrees to find a sector's area and arc length, or to find the angle from a given area or length. Apply this to real situations such as pizza slices, sprinkler coverage or curved paths. *Covers: F3, F4.*

> **Claude's note for the reviewer:** F2 'Parallel and perpendicular lines' does not say whether it means angle relationships in diagrams or slopes of lines in the coordinate plane. Slopes would likely overlap with the exam's algebra or functions domain. The objectives here treat F2 as angle relationships plus right angles. A reviewer should confirm this reading against sample questions. F1 lists only perimeter, area, similarity and the Pythagorean theorem. The triangle angle sum and quadrilateral angle facts are therefore used only as needed inside the similarity and angle objectives, not taught as separate topics. Volume, surface area and other 3-D figures are not named and are excluded.

## Logic and Sets (15%)

Read, write and reason with logical statements, and describe and combine sets using set language and Venn diagrams, including word problems built on these ideas.

Official topic lines:
- **F1** Logical operations and statements: conditional statements, conjunctions, disjunctions, negations, hypotheses, logical conclusions, converses, inverses, counterexamples, contrapositives, and logical equivalence
- **F2** Set relationships, subsets, disjoint sets, equality of sets, and Venn diagrams
- **F3** Operations on sets: union, intersection, and complement
- **F4** Applications (word problems and real situations using this domain's topics)

1. **Write and negate simple and compound statements using and, or and not** (core): Identify statements, form conjunctions, disjunctions and negations, and decide when each compound statement is true or false, including by using a truth table. The exam expects both quick truth-value checks and correct negations of tricky wordings such as 'all' and 'some' in unfamiliar sentences. *Covers: F1.*
2. **Work with conditional statements and their converse, inverse and contrapositive** (core): Name the hypothesis and conclusion of an if-then statement, write its converse, inverse and contrapositive, and tell which ones are logically equivalent to the original. Learners should also find a counterexample that shows a conditional statement is false. *Covers: F1.*
3. **Decide whether a conclusion follows logically and whether two statements are equivalent** (core): Use truth tables and known forms of reasoning to judge whether a conclusion must follow from given statements, and whether two statements say the same thing. Questions may present unfamiliar arguments in everyday words that must be translated into logical form first. *Covers: F1, F4.*
4. **Describe how sets relate using subsets, equal sets, disjoint sets and Venn diagrams** (core): List and describe sets, decide whether one set is a subset of another, whether two sets are equal, or whether they are disjoint, and show these relationships in a Venn diagram. The exam expects learners to read relationships from a diagram and to draw the right diagram from a description. *Covers: F2.*
5. **Find the union, intersection and complement of sets** (core): Combine sets using union, intersection and complement, including several operations together, and shade or read the matching region of a Venn diagram. Learners should handle both listed sets and sets described in words. *Covers: F3, F2.*
6. **Solve real-world counting problems with sets and Venn diagrams** (core): Use a two- or three-circle Venn diagram and set operations to answer word problems, such as how many people in a survey chose one option but not another. Problems may give partial counts that must be filled in step by step before the question can be answered. *Covers: F4, F2, F3.*

## Numbers (10%)

Classify and work with real numbers, use basic number theory, measure and convert quantities, use absolute value, and apply these skills to word problems and real situations. This domain is about 10% of the CLEP College Mathematics exam.

Official topic lines:
- **F1** Properties of numbers and their operations: integers and rational, irrational, and real numbers (including recognizing rational and irrational numbers)
- **F2** Elementary number theory: factors and divisibility, primes and composites, odd and even integers, and the fundamental theorem of arithmetic
- **F3** Measurement: unit conversion, scientific notation, and numerical precision
- **F4** Absolute value
- **F5** Applications (word problems and real situations using this domain's topics)

1. **Sort numbers into integers, rational, irrational and real numbers** (core): Decide whether a number such as a fraction, a decimal, a square root or pi is an integer, rational or irrational, and place it in the real number system. Questions may be direct, or may ask you to judge a statement about a group of numbers. *Covers: F1.*
2. **Use the properties of operations on real numbers** (core): Apply properties such as commutative, associative, distributive, identity and inverse, and the order of operations, to integers and other real numbers. Also decide what kind of number results when you add, subtract, multiply or divide rational and irrational numbers. *Covers: F1, F5.*
3. **Find factors and test divisibility, and tell odd from even** (core): List the factors and multiples of a whole number, use divisibility rules, and reason about odd and even results of sums and products. The exam includes both quick checks and problems that ask you to reason about any integer. *Covers: F2, F5.*
4. **Identify primes and write a number as a product of primes** (core): Tell prime from composite numbers and write any whole number as its unique product of primes (the fundamental theorem of arithmetic). Use prime factorizations to answer questions about factors, common factors and common multiples, including in word problems. *Covers: F2, F5.*
5. **Find and use the absolute value of a number** (recommended): Find the absolute value of a number or expression, and read it as the distance from zero or between two numbers on a number line. Use it in simple real situations such as differences in temperature or elevation. *Covers: F4, F5.*
6. **Write and compute with numbers in scientific notation** (core): Change numbers between standard form and scientific notation, and multiply, divide and compare them, with or without the built-in TI-30XS calculator. Apply this to very large or very small real-world quantities. *Covers: F3, F5.*
7. **Convert units and report measurements with sensible precision** (core): Convert between units in the same system and between systems, including rates and squared or cubed units, using conversion factors. Round results to a precision that fits the measurement, and solve measurement word problems with the built-in calculator when helpful. *Covers: F3, F5.*

> **Claude's note for the reviewer:** F3 'numerical precision' is not defined further; it is treated here as rounding and reporting answers to a sensible place or number of significant digits, and a reviewer should confirm how deep this goes. Absolute value (F4) is limited to numbers and simple expressions; absolute value equations and inequalities may belong to an algebra domain. Use of the built-in TI-30XS calculator (C3) is folded into the scientific notation and measurement objectives instead of being taught on its own.

## Review questions (for the owner)

The College Board's [sample questions](https://clep.collegeboard.org/prepare-for-an-exam/practice-questions-study-guides/sample-questions-college-mathematics) (read 2026-12-12) settle some of Claude's notes. Recommendations:

1. **Equations beyond linear (Algebra and Functions).** *Recommend: add one recommended objective*, "Solve simple exponential, logarithmic, quadratic and radical equations", after objective 4. One official sample asks how many years until money doubles under continuous interest, and the answer is 20 ln 2, which needs a logarithm to solve. Financial objective 8 should also say "solve for the time".
2. **Combinations inside probability.** *Recommend: keep, as written.*
3. **The 68-95-99.7 rule.** *Recommend: name it in Data objective 7*, as a conceptual idea only.
4. **Annuities and regular payments.** *Recommend: leave out for now*, as written. Neither the outline nor the sample questions mention them. Revisit if a later source shows them.
5. **Parallel and perpendicular lines.** *Recommend: add slopes to Geometry objective 1*: parallel lines have equal slopes, and perpendicular lines have slopes whose product is -1. This is short to teach, and the outline line does not limit itself to angles.
6. **Numerical precision.** *Recommend: keep*, as rounding and sensible precision.
7. **Question formats.** The samples include answers typed as numbers and true-or-false tables, not only single-choice questions. The stage 1 inputs called all questions "multiple-choice" (C1), which is not quite right. Nothing in this blueprint depends on it, but the practice stage (stage 4) should include those formats. C1 will be corrected in the next version of the inputs.
