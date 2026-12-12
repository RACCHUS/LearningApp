# CLEP College Mathematics: draft concept map (stage 2)

Status: **approved by the owner 2026-12-12 with the recommended changes** ("Approve with changes"; review questions below). The approved version, with each edit listed, is [concept_map.approved.yaml](concept_map.approved.yaml): 141 new concepts. Nothing here reaches learners yet. Written by Claude Sonnet 5.5 (`concept_map` v1) on 2026-12-12 from the [approved blueprint](blueprint.approved.yaml), batch `51dc7aa1`, cost $0.17.

**144 new concepts, 28 reused from the app's other math courses, across 49 objectives.** A reused concept means a learner who already learned it in College Algebra or Prealgebra gets credit for it here.

How to read it: under each objective, concepts are listed in learning order. **New** concepts show their one-line definition and what must be learned first. **Reused** ones name the course they come from.

## 1. Algebra and Functions (20%)

### 1.1 Solve linear equations and linear inequalities, both by algebra and from a graph
- Solving Linear Equations in One Variable (reused from CLEP College Algebra, `alg-linear-equations`)
- Linear Inequalities and Interval Notation (reused from CLEP College Algebra, `alg-linear-inequalities`)
- Linear Applications and Rate Models (reused from CLEP College Algebra, `alg-linear-models`)
- **Reading solutions from a graph** (new, `math-equation-solutions-from-graph`): Find where a graph crosses a line or another graph to solve an equation. *Needs first: Evaluating Functions and Solving f(x) = c.*
- **Inequalities from a graph** (new, `math-graph-above-below-solution`): Find where one graph lies above or below a line or another graph. *Needs first: Reading solutions from a graph, Linear Inequalities and Interval Notation.*

### 1.2 Solve a system of two linear equations by substitution, elimination or graphing
- Linear Systems in Two Variables (reused from CLEP College Algebra, `alg-linear-systems`)
- Classification: Consistent, Inconsistent, and Dependent Systems (reused from CLEP College Algebra, `alg-system-classification`)
- **Solving a system by graphing** (new, `math-system-by-graphing`): Find the solution of two linear equations as the point where their lines cross. *Needs first: Reading solutions from a graph, Linear Systems in Two Variables.*
- **Systems from real situations** (new, `math-system-word-problems`): Write two linear equations from a story and solve them, such as comparing pricing plans. *Needs first: Linear Systems in Two Variables, Linear Applications and Rate Models.*

### 1.3 Evaluate a function given as a formula, table, graph or description
- Definition of a Function (reused from CLEP College Algebra, `alg-function-definition`)
- Evaluating Functions and Solving f(x) = c (reused from CLEP College Algebra, `alg-function-evaluation`)
- **Evaluating from a table or graph** (new, `math-evaluate-from-table-graph`): Find f(a) by looking up the input in a table, or reading the height of a graph at x = a. *Needs first: Definition of a Function.*
- **Piecewise-defined functions** (new, `math-piecewise-functions`): A function with different formulas for different input intervals. *Needs first: Evaluating Functions and Solving f(x) = c.*
- **Evaluating radical, exponential and log expressions with a calculator** (new, `math-calculator-evaluation`): Use a scientific calculator's root, power, e and log keys to evaluate function values. *Needs first: Evaluating Functions and Solving f(x) = c, Laws of Exponents, Definition of Logarithm.*
- **Meaning of input and output in context** (new, `math-function-context-meaning`): Say what an input and an output stand for in a real situation, with units. *Needs first: Definition of a Function.*

### 1.4 Move between a function's formula, table, graph and verbal description
- **Shapes of basic function graphs** (new, `math-basic-function-graphs`): Recognize the typical graph shape of linear, polynomial, radical, exponential, logarithmic and piecewise functions. *Needs first: Evaluating Functions and Solving f(x) = c.*
- **Matching formula, table, graph and description** (new, `math-match-function-forms`): Choose the table, graph or words that go with a given formula, and the reverse. *Needs first: Shapes of basic function graphs, Evaluating from a table or graph.*
- Intercepts of Functions (reused from CLEP College Algebra, `alg-function-intercepts`)
- Extrema and Increasing/Decreasing Intervals (reused from CLEP College Algebra, `alg-extrema-intervals`)
- **Meaning of input and output in context** (new, `math-function-context-meaning`): Say what an input and an output stand for in a real situation, with units. *Needs first: Definition of a Function.*

### 1.5 Solve simple exponential, logarithmic, quadratic and radical equations
- Solving Quadratic Equations (reused from CLEP College Algebra, `alg-quadratic-methods`)
- Solving Exponential Equations (reused from CLEP College Algebra, `alg-exponential-equations`)
- Solving Logarithmic Equations (reused from CLEP College Algebra, `alg-logarithmic-equations`)
- Solving Radical Equations (reused from CLEP College Algebra, `alg-radical-equations`)
- **Checking for extraneous solutions** (new, `math-extraneous-solution-check`): Substitute answers back into a radical equation to reject those that do not work. *Needs first: Solving Radical Equations.*
- **Reading solutions from a graph** (new, `math-equation-solutions-from-graph`): Find where a graph crosses a line or another graph to solve an equation. *Needs first: Evaluating Functions and Solving f(x) = c.*

### 1.6 Shift and reflect the graph of a function
- Vertical and Horizontal Shifts (reused from CLEP College Algebra, `alg-shifts`)
- Reflections Across Axes (reused from CLEP College Algebra, `alg-reflections`)
- **Combined shifts and reflections** (new, `math-combined-transformations`): Describe and sketch a graph changed by a shift and a reflection together, such as f(x - 2) + 3 or -f(x). *Needs first: Vertical and Horizontal Shifts, Reflections Across Axes, Shapes of basic function graphs.*

### 1.7 Decide whether a graph is symmetric about the x-axis, the y-axis or the origin
- Even and Odd Function Symmetry (reused from CLEP College Algebra, `alg-function-symmetry`)
- **Testing a graph or equation for symmetry** (new, `math-symmetry-tests`): Test symmetry about the x-axis, y-axis or origin by replacing y with -y, x with -x, or both. *Needs first: Even and Odd Function Symmetry.*
- **Using symmetry to find points and rule out choices** (new, `math-use-symmetry`): Use a known symmetry to find mirror-image points or discard graphs that cannot match. *Needs first: Testing a graph or equation for symmetry.*

### 1.8 Model and compare linear growth and exponential growth
- **Linear versus exponential change** (new, `math-linear-vs-exponential-change`): Linear change adds the same amount each step; exponential change multiplies by the same factor. *Needs first: Linear Applications and Rate Models.*
- **Exponential models with a growth factor** (new, `math-exponential-growth-factor`): Model growth or decay with y = a * b^t, where b is the factor per step. *Needs first: Linear versus exponential change, Laws of Exponents, Understand Percent.*
- Exponential Growth, Decay, and Compound Interest (reused from CLEP College Algebra, `alg-growth-decay-models`)
- **Comparing which quantity becomes larger** (new, `math-compare-growth-over-time`): Compare linear and exponential models to see which is larger at a given time and in the long run. *Needs first: Exponential models with a growth factor, Reading solutions from a graph.*

## 2. Counting and Probability (10%)

### 2.1 Count outcomes using the multiplication rule
- **Multiplication rule for counting** (new, `math-multiplication-rule`): The number of ways to make a sequence of choices is the product of the number of options at each step. *Needs first: nothing in this course.*
- **Deciding the steps in a counting problem** (new, `math-identify-counting-steps`): Break a word problem into separate choices so the multiplication rule can be used. *Needs first: Multiplication rule for counting.*

### 2.2 Count arrangements with permutations and selections with combinations
- Factorials and Permutations (reused from CLEP College Algebra, `alg-factorials-permutations`)
- Combinations and Binomial Coefficients (reused from CLEP College Algebra, `alg-combinations`)
- **Deciding between permutations and combinations** (new, `math-order-matters-decision`): Decide whether order matters in a situation, then count with the matching method. *Needs first: Factorials and Permutations, Combinations and Binomial Coefficients.*
- **Using nPr and nCr keys** (new, `math-calculator-npr-ncr`): Compute permutations and combinations with the calculator's nPr and nCr keys. *Needs first: Factorials and Permutations, Combinations and Binomial Coefficients.*

### 2.3 Find basic probabilities and the probability of the complement
- **Basic probability** (new, `math-basic-probability`): The probability of an event is favorable outcomes divided by total equally likely outcomes. *Needs first: nothing in this course.*
- **Probability using counting methods** (new, `math-probability-with-counting`): Find favorable and total outcomes with the multiplication rule, permutations or combinations. *Needs first: Basic probability, Deciding between permutations and combinations, Multiplication rule for counting.*
- **Complement rule** (new, `math-complement-rule`): P(not A) = 1 - P(A). *Needs first: Basic probability.*
- **At least one problems** (new, `math-at-least-one-probability`): P(at least one) = 1 - P(none). *Needs first: Complement rule, Probability using counting methods.*

### 2.4 Find probabilities of unions and intersections, including mutually exclusive events
- **P(A and B) from tables and counts** (new, `math-joint-probability-from-data`): Find the probability that both events happen by counting outcomes in both from a table, diagram or list. *Needs first: Basic probability.*
- **Addition rule for P(A or B)** (new, `math-addition-rule`): P(A or B) = P(A) + P(B) - P(A and B). *Needs first: P(A and B) from tables and counts.*
- **Mutually exclusive events** (new, `math-mutually-exclusive-events`): Events that cannot both happen, so P(A or B) = P(A) + P(B). *Needs first: Addition rule for P(A or B).*

### 2.5 Find conditional probabilities and decide whether events are independent
- **Conditional probability** (new, `math-conditional-probability`): P(A|B) is the probability of A given that B has happened, P(A and B) / P(B). *Needs first: P(A and B) from tables and counts.*
- **Independent events and the multiplication rule** (new, `math-independent-events`): Events are independent if one happening does not change the probability of the other, so P(A and B) = P(A) * P(B). *Needs first: Conditional probability.*
- **Independent versus mutually exclusive** (new, `math-independent-vs-exclusive`): Mutually exclusive events cannot both happen, while independent events do not affect each other's probability. *Needs first: Independent events and the multiplication rule, Mutually exclusive events.*

### 2.6 Calculate and interpret expected value
- **Expected value** (new, `math-expected-value`): The sum of each outcome's value times its probability. *Needs first: Basic probability.*
- **Judging fairness and worth with expected value** (new, `math-fair-game-decision`): A game is fair if its expected value is 0; a positive or negative value shows whether it favors you. *Needs first: Expected value.*

## 3. Data Analysis and Statistics (15%)

### 3.1 Read values and find facts in tables, bar graphs and line graphs
- **Reading tables, bar graphs and line graphs** (new, `math-read-table-bar-line`): Pick out exact values and compare amounts from a table, bar graph or line graph. *Needs first: nothing in this course.*
- **Changes and trends over time** (new, `math-trends-changes`): Find how much a value changed and describe whether it is rising, falling or steady. *Needs first: Reading tables, bar graphs and line graphs.*

### 3.2 Read circle graphs (pie charts) and turn their percents into amounts
- **Reading circle graphs** (new, `math-read-circle-graph`): A circle graph shows each part as a share of the whole, and the shares add to 100%. *Needs first: Understand Percent.*
- **Amounts from circle graph percents** (new, `math-circle-graph-amounts`): Use the total to turn a sector's percent into an actual amount, or use an amount to find the total. *Needs first: Reading circle graphs, Finding a percent of an amount, Finding the whole from a part and percent.*

### 3.3 Read histograms and scatterplots to describe how data is spread and related
- **Reading histograms** (new, `math-read-histogram`): A histogram shows how many values fall in each range, with bars touching. *Needs first: Reading tables, bar graphs and line graphs.*
- **Reading scatterplots** (new, `math-read-scatterplot`): A scatterplot shows pairs of values as points to reveal whether two quantities rise together, move opposite ways, or are unrelated. *Needs first: Reading tables, bar graphs and line graphs.*
- **Choosing the best graph type** (new, `math-choose-graph-type`): Pick the graph that best fits the data: bar, line, circle, histogram or scatterplot. *Needs first: Reading histograms, Reading scatterplots, Reading circle graphs, Changes and trends over time.*

### 3.4 Find the mean, median, mode and range of a data set
- **Mean** (new, `math-mean`): The mean is the sum of the values divided by how many there are. *Needs first: nothing in this course.*
- **Median** (new, `math-median`): The median is the middle value of an ordered list, or the average of the two middle values. *Needs first: nothing in this course.*
- **Mode** (new, `math-mode`): The mode is the value that occurs most often. *Needs first: nothing in this course.*
- **Range** (new, `math-range`): The range is the largest value minus the smallest value. *Needs first: nothing in this course.*
- **Summaries from tables and graphs of data** (new, `math-summaries-from-tables-graphs`): Find the mean, median, mode and range when data is given in a frequency table or graph. *Needs first: Mean, Median, Mode, Range, Reading tables, bar graphs and line graphs.*
- **Finding a missing value for a given mean** (new, `math-missing-value-for-mean`): Find the unknown data value that makes the mean a stated number. *Needs first: Mean, Solving Linear Equations in One Variable.*

### 3.5 Choose and compare summaries to describe data in real situations
- **Choosing mean, median or mode** (new, `math-choose-best-center`): Decide which measure of center best describes data, especially with an unusually large or small value. *Needs first: Mean, Median, Mode.*
- **Effect of changing data on summaries** (new, `math-effect-of-changing-data`): Predict how adding, removing or changing a value changes the mean, median, mode and range. *Needs first: Choosing mean, median or mode, Range.*

### 3.6 Explain what standard deviation measures and compare spread between data sets
- **Meaning of standard deviation** (new, `math-standard-deviation-meaning`): Standard deviation measures how far values typically are from the mean. *Needs first: Mean.*
- **Comparing spread between data sets** (new, `math-compare-spread`): Judge which data set or graph has the larger standard deviation by how spread out it looks. *Needs first: Meaning of standard deviation, Range, Reading histograms.*

### 3.7 Use the ideas of the normal distribution to describe data
- **The normal curve** (new, `math-normal-curve`): A bell-shaped, symmetric curve centered at the mean and spread by the standard deviation. *Needs first: Meaning of standard deviation, Reading histograms.*
- **68-95-99.7 rule** (new, `math-empirical-rule`): About 68%, 95% and 99.7% of normal data lie within 1, 2 and 3 standard deviations of the mean. *Needs first: The normal curve.*

## 4. Financial Mathematics (20%)

### 4.1 Find percents of amounts and convert between percents, decimals and fractions
- Understand Percent (reused from Prealgebra (open textbook), `open-openstax-prealgebra-1e-6-1`)
- **Finding a percent of an amount** (new, `math-percent-of-amount`): Find a percent of a number by converting to a decimal and multiplying. *Needs first: Understand Percent.*
- **Finding what percent one number is of another** (new, `math-what-percent`): Divide the part by the whole and write the result as a percent. *Needs first: Finding a percent of an amount.*
- **Finding the whole from a part and percent** (new, `math-whole-from-percent`): Divide the part by the percent (as a decimal) to find the whole. *Needs first: Finding a percent of an amount, Solving Linear Equations in One Variable.*
- **Deciding which percent question is asked** (new, `math-identify-percent-question`): Decide whether a problem asks for the part, the percent, or the whole. *Needs first: Finding what percent one number is of another, Finding the whole from a part and percent.*

### 4.2 Calculate percent increase and percent decrease
- **Percent change** (new, `math-percent-change`): How much a value went up or down, as a percent of where it started. *Needs first: Finding what percent one number is of another.*
- **New value after a percent change** (new, `math-new-value-after-change`): Find a value after it rises or falls by a given percent. *Needs first: Percent change.*
- **Repeated percent changes** (new, `math-repeated-percent-changes`): Successive percent changes multiply; they do not add or cancel. *Needs first: New value after a percent change.*

### 4.3 Work out prices with markups, discounts and sales tax
- **Markup and selling price** (new, `math-markup-price`): Selling price = cost plus the markup, where the markup is a percent of cost. *Needs first: New value after a percent change.*
- **Discounts and sale price** (new, `math-discount-price`): Sale price = original price minus the discount, where the discount is a percent of the original. *Needs first: New value after a percent change.*
- **Successive discounts** (new, `math-multiple-discounts`): Two or more discounts applied one after another multiply the price factors. *Needs first: Discounts and sale price, Repeated percent changes.*
- **Sales tax and total price** (new, `math-sales-tax-total`): Total = price plus tax, where tax is a percent of the price. *Needs first: Finding a percent of an amount.*
- **Working backward to an original price or rate** (new, `math-work-backward-price`): Find the original price or rate from a final price after markup, discount or tax. *Needs first: Finding the whole from a part and percent, Discounts and sale price, Markup and selling price, Sales tax and total price.*

### 4.4 Find profit and loss as amounts and as percents
- **Profit and loss amounts** (new, `math-profit-loss-amount`): Profit = selling price - cost; a negative result is a loss. *Needs first: nothing in this course.*
- **Profit or loss as a percent** (new, `math-profit-percent`): Express profit or loss as a percent of cost or of selling price. *Needs first: Profit and loss amounts, Finding what percent one number is of another.*
- **Comparing deals by profit or loss** (new, `math-compare-deals`): Decide which deal gives greater profit or smaller loss using amounts and percents. *Needs first: Profit or loss as a percent.*

### 4.5 Calculate simple interest on loans and savings
- Solve Simple Interest Applications (reused from Prealgebra (open textbook), `open-openstax-prealgebra-1e-6-4`)
- **Converting time to years** (new, `math-time-in-years`): Change months or days to years for interest formulas. *Needs first: nothing in this course.*
- **Solving I = Prt for any unknown** (new, `math-simple-interest-unknowns`): Use I = Prt to find interest, principal, rate, time or total amount. *Needs first: Solve Simple Interest Applications, Converting time to years, Solving Linear Equations in One Variable.*

### 4.6 Calculate compound and continuous interest
- **Compound interest formula** (new, `math-compound-interest-formula`): A = P(1 + r/n)^(nt) gives the amount after n compoundings a year for t years. *Needs first: Solve Simple Interest Applications, Laws of Exponents, Understand Percent.*
- Exponential Growth, Decay, and Compound Interest (reused from CLEP College Algebra, `alg-growth-decay-models`)
- **Effect of compounding frequency** (new, `math-compare-compounding`): More compounding periods give a larger amount, up to a limit set by continuous compounding. *Needs first: Compound interest formula, Exponential Growth, Decay, and Compound Interest.*

### 4.7 Find and compare effective annual rates and APR
- **Effective annual rate** (new, `math-effective-annual-rate`): The yearly rate that gives the same growth as a nominal rate compounded several times a year. *Needs first: Compound interest formula, Effect of compounding frequency.*
- **APR** (new, `math-apr-meaning`): APR is the yearly cost of borrowing as a rate, stated by the lender. *Needs first: Solve Simple Interest Applications, Effective annual rate.*
- **Comparing loan and savings offers** (new, `math-compare-offers`): Use effective rates or APRs to decide which loan or savings offer is better. *Needs first: Effective annual rate, APR.*

### 4.8 Find present value and future value of money
- **Future value** (new, `math-future-value`): The amount a single deposit will grow to using simple, compound or continuous interest. *Needs first: Solving I = Prt for any unknown, Compound interest formula, Exponential Growth, Decay, and Compound Interest.*
- **Present value** (new, `math-present-value`): The amount to deposit now to reach a goal later. *Needs first: Future value, Solving Linear Equations in One Variable.*
- **Solving for time or rate in interest problems** (new, `math-solve-time-rate-financial`): Find how long or what rate is needed, using logarithms for time and roots for rate in compound formulas. *Needs first: Present value, Solving Exponential Equations, Operational Properties of Logarithms, Rational Exponents and Radical Expressions.*

## 5. Geometry (10%)

### 5.1 Find unknown angles and slopes using parallel and perpendicular lines
- **Complementary and supplementary angles** (new, `math-complementary-supplementary-angles`): Complementary angles add to 90 degrees and supplementary angles add to 180 degrees. *Needs first: nothing in this course.*
- **Perpendicular lines and right angles** (new, `math-perpendicular-angles`): Perpendicular lines meet at 90 degrees, making four right angles. *Needs first: Complementary and supplementary angles.*
- **Angles formed by a transversal** (new, `math-transversal-angle-pairs`): A line crossing two parallel lines makes equal angle pairs and supplementary pairs. *Needs first: Complementary and supplementary angles.*
- **Deciding parallel lines from angles** (new, `math-parallel-from-angles`): Two lines are parallel if a transversal makes equal corresponding or alternate angles. *Needs first: Angles formed by a transversal.*
- **Slopes of parallel and perpendicular lines** (new, `math-slopes-parallel-perpendicular`): Parallel lines have equal slopes; perpendicular lines have slopes whose product is -1. *Needs first: Equation of a Line Through Two Points.*

### 5.2 Find the perimeter and area of triangles and quadrilaterals
- **Perimeter of polygons** (new, `math-perimeter-polygons`): Perimeter is the total distance around a shape. *Needs first: nothing in this course.*
- **Area of rectangles, squares and parallelograms** (new, `math-area-rect-parallelogram`): Area = base times height. *Needs first: nothing in this course.*
- **Area of a triangle** (new, `math-area-triangle`): Area = 1/2 x base x height. *Needs first: Area of rectangles, squares and parallelograms.*
- **Area of a trapezoid** (new, `math-area-trapezoid`): Area = 1/2 x (sum of parallel sides) x height. *Needs first: Area of a triangle.*
- **Area of combined polygon shapes** (new, `math-composite-polygon-area`): Split a figure into rectangles and triangles, then add or subtract areas. *Needs first: Area of a triangle, Area of a trapezoid.*
- **Missing side from area or perimeter** (new, `math-missing-side-from-area-perimeter`): Work backward from a given area or perimeter to find an unknown side. *Needs first: Perimeter of polygons, Area of rectangles, squares and parallelograms, Solving Linear Equations in One Variable.*

### 5.3 Use the Pythagorean theorem to find missing sides of right triangles
- **Pythagorean theorem** (new, `math-pythagorean-theorem`): In a right triangle, a^2 + b^2 = c^2, where c is the hypotenuse. *Needs first: Laws of Exponents, Solving Linear Equations in One Variable.*
- **Testing for a right triangle** (new, `math-right-triangle-test`): Three lengths form a right triangle if a^2 + b^2 = c^2 for the longest side c. *Needs first: Pythagorean theorem.*
- **Pythagorean theorem in real settings** (new, `math-pythagorean-applications`): Use the theorem for ladders, rectangle diagonals, distances and heights. *Needs first: Pythagorean theorem, Area of a triangle.*

### 5.4 Use similar triangles and quadrilaterals to find missing lengths
- **Similar figures** (new, `math-similar-figures`): Figures are similar if their angles match and their sides are proportional. *Needs first: nothing in this course.*
- **Missing lengths in similar figures** (new, `math-similar-missing-lengths`): Set up a proportion of corresponding sides to find an unknown length. *Needs first: Similar figures, Solve Proportions and their Applications.*
- **Scale factor, perimeter and area** (new, `math-scale-factor-perimeter-area`): If lengths scale by k, perimeter scales by k and area by k squared. *Needs first: Similar figures, Perimeter of polygons, Area of rectangles, squares and parallelograms.*
- Solve Proportions and their Applications (reused from Prealgebra (open textbook), `open-openstax-prealgebra-1e-6-5`)

### 5.5 Find the circumference and area of a circle
- **Circumference of a circle** (new, `math-circle-circumference`): Circumference = 2 pi r = pi d. *Needs first: Perimeter of polygons.*
- **Area of a circle** (new, `math-circle-area`): Area = pi r^2. *Needs first: Area of rectangles, squares and parallelograms, Laws of Exponents.*
- **Radius from circumference or area** (new, `math-circle-radius-backward`): Work backward from a circle's circumference or area to find its radius. *Needs first: Circumference of a circle, Area of a circle, Solving Linear Equations in One Variable.*
- **Shapes combining circles and rectangles** (new, `math-composite-circle-shapes`): Find area or perimeter of figures built from circles, parts of circles and polygons. *Needs first: Area of a circle, Circumference of a circle, Area of combined polygon shapes.*

### 5.6 Find central angles, inscribed angles and their arcs
- **Central angles and arcs** (new, `math-central-angle-arc`): A central angle has the same degree measure as the arc it cuts off. *Needs first: Complementary and supplementary angles.*
- **Inscribed angles** (new, `math-inscribed-angle`): An inscribed angle is half of its intercepted arc. *Needs first: Central angles and arcs.*
- **Inscribed angle on a diameter** (new, `math-inscribed-angle-diameter`): An inscribed angle that stands on a diameter is a right angle. *Needs first: Inscribed angles.*

### 5.7 Find the arc length and area of a sector
- **Area of a sector** (new, `math-sector-area`): Sector area = (central angle / 360) x pi r^2. *Needs first: Area of a circle, Central angles and arcs.*
- **Arc length** (new, `math-arc-length`): Arc length = (central angle / 360) x 2 pi r. *Needs first: Circumference of a circle, Central angles and arcs.*
- **Angle from sector area or arc length** (new, `math-sector-unknown-angle`): Find the central angle (or radius) from a given sector area or arc length. *Needs first: Area of a sector, Arc length.*

## 6. Logic and Sets (15%)

### 6.1 Write and negate simple and compound statements using and, or and not
- **Statements** (new, `math-logical-statement`): A statement is a sentence that is either true or false. *Needs first: nothing in this course.*
- **Negation** (new, `math-negation`): The negation of a statement has the opposite truth value. *Needs first: Statements.*
- **And and or statements** (new, `math-conjunction-disjunction`): 'p and q' is true only if both are true; 'p or q' is true if at least one is true. *Needs first: Statements.*
- **Truth tables** (new, `math-truth-tables`): A table listing the truth value of a compound statement for every combination of truth values of its parts. *Needs first: And and or statements, Negation.*
- **Negating all, some and none statements** (new, `math-negate-quantified-statements`): The negation of 'all' is 'some are not'; the negation of 'some' is 'none'. *Needs first: Negation, And and or statements.*

### 6.2 Work with conditional statements and their converse, inverse and contrapositive
- **If-then statements** (new, `math-conditional-statement`): A conditional 'if p then q' has a hypothesis p and a conclusion q, and is false only when p is true and q is false. *Needs first: Statements.*
- **Converse, inverse and contrapositive** (new, `math-converse-inverse-contrapositive`): Three related if-then statements; only the contrapositive is equivalent to the original. *Needs first: If-then statements, Negation.*
- **Counterexamples** (new, `math-counterexample`): A case where the hypothesis is true and the conclusion is false shows a conditional is false. *Needs first: If-then statements, Negating all, some and none statements.*

### 6.3 Decide whether a conclusion follows logically and whether two statements are equivalent
- **Equivalent statements** (new, `math-logical-equivalence`): Two statements are equivalent if they have the same truth value in every case. *Needs first: Truth tables, Converse, inverse and contrapositive.*
- **Valid arguments** (new, `math-valid-arguments`): An argument is valid if the conclusion must be true whenever all the premises are true. *Needs first: Truth tables, If-then statements.*
- **Standard argument forms** (new, `math-standard-argument-forms`): Known valid forms such as modus ponens, modus tollens and chains, and invalid ones such as affirming the conclusion. *Needs first: Valid arguments.*
- **Translating everyday arguments into logic** (new, `math-translate-arguments`): Turn a sentence or argument in everyday words into symbolic statements. *Needs first: And and or statements, If-then statements, Negation.*

### 6.4 Describe how sets relate using subsets, equal sets, disjoint sets and Venn diagrams
- **Sets and set notation** (new, `math-set-notation`): A set is a collection of items, written in braces by listing or by describing them. *Needs first: nothing in this course.*
- **Subsets and equal sets** (new, `math-subset-equal-sets`): A is a subset of B if every element of A is in B; sets are equal if they have exactly the same elements. *Needs first: Sets and set notation.*
- **Disjoint sets** (new, `math-disjoint-sets`): Sets with no elements in common. *Needs first: Sets and set notation.*
- **Venn diagrams** (new, `math-venn-diagram-basics`): A diagram of overlapping circles in a rectangle showing how sets relate. *Needs first: Subsets and equal sets, Disjoint sets.*

### 6.5 Find the union, intersection and complement of sets
- **Union and intersection** (new, `math-set-union-intersection`): A union B has the elements in either set; A intersect B has the elements in both. *Needs first: Sets and set notation.*
- **Complement of a set** (new, `math-set-complement`): The complement of A is everything in the universal set that is not in A. *Needs first: Sets and set notation.*
- **Combining several set operations** (new, `math-combined-set-operations`): Work out expressions mixing union, intersection and complement, such as (A union B)'. *Needs first: Union and intersection, Complement of a set.*
- **Shading and reading Venn regions** (new, `math-venn-region-shading`): Shade or read the region of a Venn diagram that matches a set expression. *Needs first: Venn diagrams, Combining several set operations.*

### 6.6 Solve real-world counting problems with sets and Venn diagrams
- **Counting with two-circle Venn diagrams** (new, `math-two-set-venn-problems`): Use a two-circle Venn diagram to find counts such as 'one option but not the other'. *Needs first: Shading and reading Venn regions.*
- **Counting with three-circle Venn diagrams** (new, `math-three-set-venn-problems`): Use a three-circle Venn diagram to fill in partial counts step by step and answer survey questions. *Needs first: Counting with two-circle Venn diagrams.*

## 7. Numbers (10%)

### 7.1 Sort numbers into integers, rational, irrational and real numbers
- Subsets of the Real Numbers (reused from CLEP College Algebra, `alg-real-number-subsets`)
- **Rational versus irrational numbers** (new, `math-rational-irrational-decimals`): Rational numbers are fractions, with decimals that end or repeat; irrational numbers have decimals that never end or repeat. *Needs first: Subsets of the Real Numbers.*
- **Judging statements about number groups** (new, `math-number-set-statements`): Decide whether statements about integers, rational, irrational and real numbers are true. *Needs first: Subsets of the Real Numbers, Rational versus irrational numbers.*

### 7.2 Use the properties of operations on real numbers
- Field Axioms and Algebraic Properties (reused from CLEP College Algebra, `alg-field-properties`)
- **Order of operations** (new, `math-order-of-operations`): Evaluate parentheses, exponents, multiplication and division, then addition and subtraction. *Needs first: nothing in this course.*
- **Results of operations on rational and irrational numbers** (new, `math-closure-rational-irrational`): Know whether a sum, difference, product or quotient of rational and irrational numbers is rational or irrational. *Needs first: Rational versus irrational numbers.*

### 7.3 Find factors and test divisibility, and tell odd from even
- **Factors and multiples** (new, `math-factors-multiples`): Factors divide a number evenly; multiples are the products of a number with whole numbers. *Needs first: nothing in this course.*
- **Divisibility rules** (new, `math-divisibility-rules`): Quick tests for divisibility by 2, 3, 4, 5, 6, 8, 9 and 10. *Needs first: Factors and multiples.*
- **Odd and even reasoning** (new, `math-odd-even-reasoning`): Reason about whether sums and products of integers are odd or even. *Needs first: Factors and multiples.*

### 7.4 Identify primes and write a number as a product of primes
- **Primes and composites** (new, `math-primes-composites`): A prime has exactly two factors, 1 and itself; a composite has more. *Needs first: Factors and multiples.*
- Divisibility and Prime Factorization (reused from CLEP College Algebra, `alg-divisibility-primes`)
- **Common factors and multiples from prime factorizations** (new, `math-gcf-lcm-from-primes`): Use prime factorizations to find the greatest common factor and least common multiple. *Needs first: Divisibility and Prime Factorization, Primes and composites.*

### 7.5 Find and use the absolute value of a number
- Piecewise Definition of Absolute Value (reused from CLEP College Algebra, `alg-absolute-value-definition`)
- Distance on the Real Number Line (reused from CLEP College Algebra, `alg-distance-real-line`)
- **Absolute value in real situations** (new, `math-absolute-value-real-situations`): Use absolute value for differences such as temperature or elevation. *Needs first: Distance on the Real Number Line.*

### 7.6 Write and compute with numbers in scientific notation
- Scientific Notation (reused from CLEP College Algebra, `alg-scientific-notation`)
- **Multiplying and dividing in scientific notation** (new, `math-sci-notation-multiply-divide`): Multiply the coefficients and add exponents, or divide coefficients and subtract exponents, then fix the form. *Needs first: Scientific Notation, Laws of Exponents.*
- **Comparing numbers in scientific notation** (new, `math-sci-notation-compare`): Compare exponents first, then coefficients. *Needs first: Scientific Notation.*
- **Scientific notation on the calculator** (new, `math-sci-notation-calculator`): Enter and read numbers in scientific notation on the TI-30XS. *Needs first: Scientific Notation.*

### 7.7 Convert units and report measurements with sensible precision
- **Converting units with conversion factors** (new, `math-unit-conversion-factors`): Multiply by fractions equal to 1 so the unwanted unit cancels. *Needs first: Solve Proportions and their Applications.*
- **Converting between measurement systems** (new, `math-convert-between-systems`): Convert between metric and US customary units with conversion factors. *Needs first: Converting units with conversion factors.*
- **Converting rates** (new, `math-rate-conversion`): Convert both units in a rate, such as miles per hour to feet per second. *Needs first: Converting units with conversion factors.*
- **Converting squared and cubed units** (new, `math-area-volume-unit-conversion`): Square or cube the conversion factor when converting area or volume. *Needs first: Converting units with conversion factors.*
- **Sensible precision in measurements** (new, `math-measurement-precision-rounding`): Round results to a precision that matches the given measurements. *Needs first: nothing in this course.*

## Claude's notes for the reviewer

Not reused: open-openstax-prealgebra-1e-6-2 (percent applications and percent change bundled together, broader than 4.1 or 4.2 alone), open-openstax-prealgebra-1e-6-3 (includes commission, which is outside 4.3), open-openstax-college-algebra-1e-1-1 through 1-6 (textbook sections that are broader than any one concept here), alg-linear-models only used as is for word problems. alg-growth-decay-models is reused for continuous compounding (4.6, 4.8) and for exponential decay in 1.8; ordinary compound interest and a*b^t models are new concepts. alg-factorials-permutations and alg-combinations are reused for 2.2 as they match. alg-divisibility-primes is reused for 7.4 only; 7.3 factors and divisibility are new since the existing concept is about prime factorization. 3.2 uses percent concepts from 4.1 as prerequisites, so learners may want 4.1 first. Domain 6 logic and domain 3 conceptual standard deviation and normal distribution have no existing concepts. 5.2 has six concepts, more than the usual two to four, because each shape has its own formula; reviewers may want to merge some. 2.4 and 2.5 overlap with 6.5 and 6.6 (set union and intersection); the concepts were kept separate because probability and set counting are different skills. 1.4 and 1.5 both involve graph reading, so math-equation-solutions-from-graph is shared by 1.1, 1.2 and 1.5.
## Review questions (for the owner)

1. **Size.** 144 new concepts is about three per objective. That is fine-grained, but it matches how the app tracks what a learner knows, one concept at a time. *Recommend: keep it.*
2. **Calculator-only concepts.** `math-calculator-evaluation`, `math-calculator-npr-ncr` and `math-sci-notation-calculator` teach a calculator step rather than an idea. *Recommend: fold each into the concept it supports.* The calculator steps then become part of those lessons. This makes 141 new concepts.
3. **Order: circle graphs before percents.** Objective 3.2 (circle graphs) needs percents, which are taught in 4.1. The map already lists the percent concepts as prerequisites, so the app sends a learner back to them when needed. *Recommend: no change.*
4. **Probability versus sets.** Unions and intersections appear both in probability (2.4, 2.5) and in sets (6.5, 6.6). They are kept as separate concepts because counting with sets and finding a probability are different skills. *Recommend: keep, but make `math-addition-rule` list `math-set-union-intersection` as a prerequisite.*
5. **For the next run, not this one.** The single request used 30,474 of its 32,000 output tokens. Any re-run should split the course into two requests or raise the limit, so a long reply is never cut off.
