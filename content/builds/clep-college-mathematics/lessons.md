# CLEP College Mathematics: all 49 lessons (stage 3)

Status: **for owner review**. Pack `clep_lesson` v1 (Sonnet 5.5, low effort). Batches `ffa51893` (pilot, 3 lessons, $0.065) and `0ee1ef3f` (47 lessons, $0.98). Total $1.05.

## How these were checked

1. **Builder checks** on every lesson:
   - every part of the lesson is present, and the table is a real table;
   - every concept is taught and has a question;
   - each question has 4 different options and one note per wrong option;
   - math answers are checked with SymPy, as the learner sees them;
   - text that would show as math, a bare `|` inside a table cell, and leftover drafting are all caught.
2. **Five AI reviews** (Claude Code subagents, not a person) re-solved every worked example, real-world figure and question with Python.
3. **Hand corrections**: 101 exact edits, listed with reasons in `corrections/clep_lesson.yaml`. Each output file keeps Claude's original text as `raw_output`. Who found them: builder checks 36, AI review 63, pilot review page 1, notation check 1.

What the corrections fixed:
- **Wrong answer keys: 4.** Lesson 1.8 (t = 7, not 8), 5.7 (45°, not 90°), 7.3 (digit 2) and 7.7 (11 ft, matching the lesson's own rounding rule).
- **Questions with two correct options: 2.** Lessons 2.3 and 2.5. In 2.3 the model had padded its own math check so it would pass. New numbers or options were written for both.
- **Nonsense options replaced: 3**, in lessons 6.1 and 7.3.
- **Wrong calculator keys in 7 lessons**, for the TI-30XS MultiView: e^x is 2nd + ln; √ is 2nd + x²; π and ×10ⁿ have their own keys; data opens the lists.
- **Explanations or wrong-answer notes that named the wrong mistake**, small rounding slips, an impossible trapezoid, two tables broken by `|`, and leftover drafting.

**All 49 lessons now pass every check.** Nothing has gone into the app yet: assembling the course manifest is the next step.

Review questions:
1. Is the reading level and length right? (The same questions as the pilot.)
2. Are you comfortable with the process: Claude writes, checks and AI reviews catch errors, and hand corrections fix them with a record? The alternative is to regenerate every lesson with a problem and review it again.
3. Anything to change before I assemble the course?

| Lesson | Title | Hand corrections |
|---|---|---|
| 1.1 | 📈 Solving Linear Equations and Inequalities | 8 |
| 1.2 | 📈 Solving Systems of Two Linear Equations |  |
| 1.3 | 🧮 Evaluating Functions in Any Form | 3 |
| 1.4 | 📈 Formulas, Tables, Graphs and Words |  |
| 1.5 | 🧮 Solving Quadratic, Exponential, Log and Radical Equations |  |
| 1.6 | 🪞 Shifting and Reflecting Graphs | 1 |
| 1.7 | 🪞 Symmetry: x-axis, y-axis and Origin |  |
| 1.8 | 📈 Linear and Exponential Growth Models | 9 |
| 2.1 | 🔢 Counting Outcomes with the Multiplication Rule |  |
| 2.2 | 🎲 Permutations and Combinations: Order or Not? | 4 |
| 2.3 | 🎲 Probability and the Complement Rule | 5 |
| 2.4 | 🎲 Probability of A and B, A or B | 1 |
| 2.5 | 🎲 Conditional Probability and Independent Events | 7 |
| 2.6 | 🎲 Expected Value: Is the Game Worth It? |  |
| 3.1 | 📊 Reading Tables, Bar Graphs and Line Graphs | 1 |
| 3.2 | 🥧 Reading Circle Graphs and Finding Amounts |  |
| 3.3 | 📊 Histograms and Scatterplots |  |
| 3.4 | 📊 Mean, Median, Mode and Range |  |
| 3.5 | 📊 Choosing and Comparing Data Summaries | 4 |
| 3.6 | 📊 Standard Deviation: Measuring Spread |  |
| 3.7 | 🔔 The Normal Curve and the 68-95-99.7 Rule |  |
| 4.1 | 💯 Percents: Part, Percent and Whole |  |
| 4.2 | 📈 Percent Increase and Decrease |  |
| 4.3 | 🏷️ Markups, Discounts and Sales Tax |  |
| 4.4 | 💰 Profit and Loss: Amounts and Percents |  |
| 4.5 | 💰 Simple Interest on Loans and Savings | 2 |
| 4.6 | 💰 Compound and Continuous Interest | 1 |
| 4.7 | 🏦 Effective Annual Rate, APR, and Comparing Offers |  |
| 4.8 | 💰 Present and Future Value of Money |  |
| 5.1 | 📐 Parallel and Perpendicular Lines: Angles and Slopes | 3 |
| 5.2 | 📐 Perimeter and Area of Polygons | 4 |
| 5.3 | 📐 Pythagorean Theorem: Missing Sides | 2 |
| 5.4 | 📐 Similar Figures and Missing Lengths |  |
| 5.5 | ⭕ Circles: Circumference and Area | 1 |
| 5.6 | ⭕ Central and Inscribed Angles in Circles |  |
| 5.7 | 🍕 Sector Area and Arc Length | 3 |
| 6.1 | 🧠 Statements, And, Or and Not | 3 |
| 6.2 | 🔀 If-Then Statements and Their Relatives |  |
| 6.3 | 🧠 Valid Arguments and Equivalent Statements |  |
| 6.4 | 🔵 Sets, Subsets, and Venn Diagrams |  |
| 6.5 | 🔵 Union, Intersection and Complement of Sets | 1 |
| 6.6 | 🔵 Counting with Venn Diagrams | 2 |
| 7.1 | 🔢 Sorting Numbers: Integers to Real Numbers | 1 |
| 7.2 | 🧮 Properties and Results of Real Number Operations | 5 |
| 7.3 | 🔢 Factors, Divisibility, Odd and Even | 6 |
| 7.4 | 🔢 Primes and Prime Factorization | 4 |
| 7.5 | 📏 Absolute Value and Distance | 7 |
| 7.6 | 🔬 Scientific Notation: Write, Compute, Compare | 6 |
| 7.7 | 📏 Unit Conversion and Sensible Precision | 6 |

---

## 1.1 📈 Solving Linear Equations and Inequalities

*Solve linear equations and inequalities by algebra, build them from word problems, and read their solutions from a graph.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 5.2 Linear Equations in One Variable with Applications, https://openstax.org/books/contemporary-mathematics/pages/5-2-linear-equations-in-one-variable-with-applications; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 5.3 Linear Inequalities in One Variable with Applications, https://openstax.org/books/contemporary-mathematics/pages/5-3-linear-inequalities-in-one-variable-with-applications; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 5.5 Graphing Linear Equations and Inequalities, https://openstax.org/books/contemporary-mathematics/pages/5-5-graphing-linear-equations-and-inequalities  
Hand corrections: 8 (the stated mistake does not give 15/7; SymPy check rewritten without solve(); the keyed x = 3 is right; misconceptions matched to the mistakes that give each option; new numbers so each wrong option comes from a real mistake exactly; ...)

**Terms**

- **linear equation**: An equation where the variable appears only to the first power, such as $2x+3=11$.
- **inverse operation**: An operation that undoes another one, like subtracting undoes adding.
- **LCD**: The least common denominator, the smallest number every denominator divides into evenly.
- **interval notation**: A way to write a set of numbers using endpoints, with brackets for included endpoints and parentheses for excluded ones.
- **compound inequality**: Two inequalities joined together, such as $1<x+2\le 7$.
- **rate of change**: How much the output changes for each 1 unit increase in the input; the slope $m$ in $y=mx+b$.
- **initial value**: The output when the input is 0; the starting amount $b$ in $y=mx+b$.
- **intersection point**: The point where two graphs cross; its x-value solves $f(x)=g(x)$.
- **above or below a graph**: A graph is above another where its y-values are larger for the same x, and below where they are smaller.

### Solving linear equations

A **linear equation** has a variable with no powers other than 1. To solve it, get the variable alone using **inverse operations**: do the opposite of what was done to it, and do the same thing to both sides.

1. If there are fractions, multiply every term by the **LCD** to clear the denominators.
2. Expand parentheses with the distributive property: $a(b+c)=ab+ac$.
3. Combine like terms on each side.
4. Move variable terms to one side and numbers to the other by adding or subtracting.
5. Divide by the number in front of the variable.
6. Check by putting your answer back into the original equation.

### Parentheses and fractions

Solve $3(x-2)=\frac{x}{2}+4$.

1. Expand: $3x-6=\frac{x}{2}+4$.
2. The LCD is 2. Multiply every term by 2: $6x-12=x+8$.
3. Subtract $x$ from both sides: $5x-12=8$.
4. Add 12: $5x=20$.
5. Divide by 5: $x=4$.
6. Check: left $3(2)=6$, right $2+4=6$. 

Answer: $x=4$.

### Linear inequalities and interval notation

An inequality uses $<,\ >,\ \le,\ \ge$. You solve it with the same steps as an equation, with one special rule: **when you multiply or divide both sides by a negative number, reverse the inequality sign.**

**Interval notation** writes the answer using endpoints. A parenthesis $($ means the endpoint is not included (for $<$ or $>$). A bracket $[$ means it is included (for $\le$ or $\ge$). Infinity always gets a parenthesis. On a number line, use an open circle for not included and a filled circle for included.

A **compound inequality** like $a<x\le b$ is solved by doing each step to all three parts. It is written $(a,b]$.

### Negative divisor

Solve $-3x+5\ge 14$ and write the answer in interval notation.

1. Subtract 5: $-3x\ge 9$.
2. Divide by $-3$ and reverse the sign: $x\le -3$.
3. Interval notation: $(-\infty,-3]$.

Check $x=-4$: $-3(-4)+5=17\ge14$. True.

Compound: solve $-1<2x+3\le 9$. Subtract 3 from all parts: $-4<2x\le 6$. Divide by 2: $-2<x\le 3$. Answer: $(-2,3]$.

### Linear models

Many word problems follow $y=mx+b$. The number $m$ is the **rate of change**, the amount added for each 1 unit of $x$ (per hour, per item, per mile). The number $b$ is the **initial value**, the amount at $x=0$ (a fee, a starting balance).

1. Say what $x$ and $y$ stand for.
2. Find the rate: it follows words like "per" or "each".
3. Find the fixed amount: a starting value or one-time fee.
4. Write $y=mx+b$, then solve the equation or inequality the question asks for.

Common forms: cost $C=\text{fixed}+\text{unit cost}\cdot x$; revenue $R=\text{price}\cdot x$; distance $d=rt$; mixture: amount of substance $=$ percent $\times$ amount of mixture.

### Cost and mixture

A plumber charges a $\$45$ visit fee plus $\$30$ per hour. How many hours can you hire for $\$165$?

1. $C=30h+45$.
2. Set $30h+45=165$.
3. Subtract 45: $30h=120$.
4. Divide: $h=4$.

Answer: 4 hours.

Mixture: how many liters of $20\%$ salt solution must be added to 10 L of $50\%$ solution to make $30\%$? Let $x$ be liters added. Salt: $0.20x+0.50(10)=0.30(x+10)$. So $0.2x+5=0.3x+3$. Subtract $0.2x$ and 3: $2=0.1x$, so $x=20$ L.

### Reading equation solutions from a graph

To solve $f(x)=c$ from a graph, draw (or imagine) the horizontal line $y=c$. The solutions are the **x-values** of the points where the graph meets that line. To solve $f(x)=g(x)$, find where the two graphs cross, and read the x-values of those **intersection points**.

1. Locate $y=c$ on the vertical axis.
2. Go across to the graph.
3. Drop straight down to the x-axis and read the x-value.
4. Count every crossing. A curve may cross more than once, so there may be several solutions.

This works for lines, curves, exponentials, radicals and piecewise graphs. Readings from a picture are approximate. Give the x-value, not the y-value.

### Reading a crossing

A line passes through $(0,1)$ and $(4,9)$. Solve $f(x)=5$ from the graph.

1. The line rises 8 over 4, so the slope is 2 and $f(x)=2x+1$.
2. On the graph, the height $y=5$ is met at the point $(2,5)$.
3. The solution is the x-value: $x=2$.

Check by algebra: $2x+1=5$ gives $x=2$.

### Inequalities from a graph

To solve $f(x)>c$, find the x-values where the graph is **above** the line $y=c$. For $f(x)<c$, find where it is **below**. For $f(x)>g(x)$, find where the graph of $f$ is higher than the graph of $g$.

1. Find the crossing points. They are the endpoints.
2. Look at which stretch of x-values has the graph above (or below).
3. Write the stretch as an interval. Use parentheses for $<,>$ and brackets for $\le,\ge$.
4. Show it on a number line with circles at the endpoints and a shaded stretch.

For a line with a positive slope crossing $y=c$ at $x=a$, $f(x)>c$ means $x>a$, so $(a,\infty)$.

### Above and below

The graph of $f(x)=2x+1$ crosses $y=5$ at $x=2$. Solve $f(x)\le 5$.

1. The line rises to the right, so it is below $y=5$ to the left of $x=2$.
2. The crossing counts because of $\le$, so use a bracket.
3. Answer: $(-\infty,2]$.

Two lines: $f(x)=x+1$ and $g(x)=-x+5$ cross where $x+1=-x+5$, so $x=2$. Where is $f(x)>g(x)$? For $x=3$: $f=4$, $g=2$. So $f$ is higher: $(2,\infty)$.

### Choosing a phone plan

Plan A costs $\$20$ a month plus $\$5$ per GB: $A=5g+20$. Plan B costs $\$50$ a month with unlimited data: $B=50$. When is Plan A cheaper?

Solve $5g+20<50$. Subtract 20: $5g<30$. Divide by 5: $g<6$. Plan A is cheaper below 6 GB. On a graph, the line for A is below the flat line for B left of $g=6$, where they cross.

### Equations versus inequalities

| Idea | Equation | Inequality |
|---|---|---|
| Answer | One value, such as $x=4$ | A set of values, such as $x\le 4$ |
| Negative divide | Keep $=$ | Reverse the sign |
| Included endpoint | Not applicable | $\le,\ \ge$ use $[\ ]$ |
| Excluded endpoint | Not applicable | $<,\ >$ use $(\ )$ |
| On a graph | Where graphs meet | Where one graph is above or below |

### Common mistakes

- **Not reversing the sign.** Dividing by $-2$ in $-2x<6$ gives $x>-3$, not $x<-3$. Always check the sign of the divisor.
- **Missing a term when clearing fractions.** Multiply every term by the LCD, including whole numbers.
- **Bad distribution.** $3(x-2)=3x-6$, not $3x-2$.
- **Wrong brackets.** Infinity always gets a parenthesis, and $<$ never gets a bracket.
- **Swapping $m$ and $b$.** The fixed fee is $b$. The "per" amount is $m$.
- **Reading the y-value as the answer.** Solutions are x-values.
- **Missing crossings.** Count every point where the graph meets the line.

### Remember

Solve equations and inequalities by undoing operations on both sides, and reverse an inequality sign whenever you multiply or divide by a negative. On a graph, the solution of an equation is the x-value of a crossing, and the solution of an inequality is the stretch of x-values where one graph is above or below the other.

### Recap

- Solve linear equations: clear fractions with the LCD, distribute, combine like terms, isolate $x$.
- Inequalities follow the same steps but flip the sign when dividing by a negative.
- Write answers in interval notation: brackets include the endpoint, parentheses do not.
- Models use $y=mx+b$ with rate $m$ and starting value $b$.
- Solve $f(x)=c$ or $f(x)=g(x)$ by reading the x-values of crossings.
- Solve $f(x)>c$ or $f(x)<g(x)$ by finding where one graph is above or below, and write the interval.

### Check your understanding

1. Solve $2(x+3)=\frac{x}{3}+11$.

   **A. $x=3$** (correct)
   B. $x=-3$
   C. $x=15$
   D. $x=\frac{15}{7}$

   *Why:* Multiply by 3: $6x+18=x+33$. Then $5x=15$, so $x=3$. Choosing $\frac{15}{7}$ comes from adding $x$ to both sides instead of subtracting it, which gives $7x=15$.

2. Which interval is the solution of $-4x+3>15$?

   **A. $(-\infty,-3)$** (correct)
   B. $(-3,\infty)$
   C. $(-\infty,-3]$
   D. $(3,\infty)$

   *Why:* Subtract 3: $-4x>12$. Dividing by $-4$ reverses the sign: $x<-3$, so $(-\infty,-3)$. Option $(-3,\infty)$ forgets to reverse the sign.

3. A gym charges a $\$30$ sign-up fee plus $\$15$ per month. After how many months has a member paid exactly $\$180$?

   **A. 10** (correct)
   B. 12
   C. 14
   D. 5

   *Why:* $15m+30=180$, so $15m=150$ and $m=10$. Choosing 12 comes from dividing 180 by 15 without removing the fee.

4. The graph of $f$ crosses the line $y=4$ at the points $(-2,4)$ and $(3,4)$. What are the solutions of $f(x)=4$?

   **A. $x=-2$ and $x=3$** (correct)
   B. $x=4$
   C. $x=3$ only
   D. $y=-2$ and $y=3$

   *Why:* Solutions are the x-values of every crossing with $y=4$, which are $-2$ and $3$. Choosing $x=3$ only misses the second crossing.

5. Graph $f$ is above graph $g$ for x-values between their crossings at $x=-1$ and $x=4$, and below elsewhere. Which interval solves $f(x)<g(x)$ for these graphs?

   **A. $(-\infty,-1)\cup(4,\infty)$** (correct)
   B. $(-1,4)$
   C. $[-1,4]$
   D. $(-\infty,4)$

   *Why:* $f<g$ where $f$ is below $g$, which is outside the crossings. At the crossings they are equal, so those endpoints are excluded. $(-1,4)$ is where $f$ is above.

---

## 1.2 📈 Solving Systems of Two Linear Equations

*Find where two lines meet using substitution, elimination or a graph, classify the system, and solve word problems such as comparing pricing plans.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 5.9 Systems of Linear Equations in Two Variables, https://openstax.org/books/contemporary-mathematics/pages/5-9-systems-of-linear-equations-in-two-variables  

**Terms**

- **system of linear equations**: Two or more linear equations that use the same variables and are solved together.
- **substitution**: A method where you solve one equation for a variable and put that expression into the other equation.
- **elimination**: A method where you add or subtract the equations so that one variable cancels.
- **consistent independent system**: A system whose lines cross at exactly one point, so it has one solution.
- **inconsistent system**: A system of parallel lines that never meet, so it has no solution.
- **dependent system**: A system whose two equations describe the same line, so it has infinitely many solutions.
- **point of intersection**: The point where two graphs cross; its (x, y) values satisfy both equations.
- **break-even point**: The input value where two plans or quantities are equal, such as the same cost.

### What a system is and what its solution means

A **system of linear equations** is two equations with the same two variables, such as $x+y=5$ and $x-y=1$. The **solution** is the pair $(x,y)$ that makes both equations true at once. On a graph it is the point where the two lines cross.

There are two main algebra methods. Both turn two equations into one equation with one variable.

### Method 1: Substitution

**Substitution** works best when one variable is easy to get alone.

1. Solve one equation for $x$ or $y$.
2. Put that expression into the other equation.
3. Solve the one-variable equation.
4. Put the answer back to find the other variable.
5. Check in both original equations.

### Substitution example

Solve $y=2x+1$ and $3x+y=11$.

1. The first equation already gives $y$. Substitute: $3x+(2x+1)=11$.
2. Combine: $5x+1=11$, so $5x=10$ and $x=2$.
3. Find $y$: $y=2(2)+1=5$.
4. Check: $3(2)+5=11$ is true, and $5=2(2)+1$ is true.

Answer: $(2,5)$.

### Method 2: Elimination

**Elimination** works best when both equations are in the form $ax+by=c$.

1. Multiply one or both equations so a variable has opposite coefficients (like $3y$ and $-3y$).
2. Add the equations. That variable cancels.
3. Solve for the remaining variable.
4. Put it into an original equation to find the other.
5. Check in both equations.

### Elimination example

Solve $2x+3y=12$ and $4x-y=10$.

1. Multiply the second equation by 3: $12x-3y=30$.
2. Add to the first: $2x+3y+12x-3y=12+30$, so $14x=42$ and $x=3$.
3. Put $x=3$ into $4x-y=10$: $12-y=10$, so $y=2$.
4. Check in the first: $2(3)+3(2)=12$. True.

Answer: $(3,2)$.

### Classifying systems: one, none or infinitely many

When you solve, watch what happens to the variables.

1. **One solution** (consistent independent): you get a value like $x=3$. The lines cross once and have different slopes.
2. **No solution** (inconsistent): the variables vanish and you get a false statement like $0=5$. The lines are parallel: same slope, different intercepts.
3. **Infinitely many solutions** (consistent dependent): the variables vanish and you get a true statement like $0=0$. Both equations are the same line.

### Classification example

Classify $x+2y=4$ and $2x+4y=7$.

1. Multiply the first equation by $-2$: $-2x-4y=-8$.
2. Add to the second: $0=-1$.
3. This is false, so the lines never meet.

Answer: no solution (inconsistent, parallel lines). If the second equation were $2x+4y=8$, you would get $0=0$ and infinitely many solutions.

### Solving by graphing

To solve by **graphing**, draw both lines and read the **point of intersection**.

1. Put each equation in the form $y=mx+b$ (slope $m$, $y$-intercept $b$).
2. Plot the $y$-intercept, then use the slope (rise over run) to find more points.
3. Draw both lines and find where they cross.
4. Check the point in both equations, because a graph read by eye can be slightly off.

Parallel lines mean no solution. Two lines on top of each other mean infinitely many.

### Graphing example

Solve $y=x+1$ and $y=-x+5$ by graphing.

1. Line 1: start at $(0,1)$, slope 1, so points $(1,2)$, $(2,3)$.
2. Line 2: start at $(0,5)$, slope $-1$, so points $(1,4)$, $(2,3)$.
3. Both lines pass through $(2,3)$.
4. Check: $3=2+1$ and $3=-2+5$. Both true.

Answer: $(2,3)$.

### Systems from word problems

To solve a story problem:

1. Define a variable for each unknown quantity.
2. Write one equation for each condition in the story.
3. Solve by substitution or elimination.
4. Say what the answer means, with units.

In pricing plans, a plan costs $\text{fixed fee}+\text{rate}\times\text{amount}$. Setting two plans equal finds where they cost the same.

### Pricing plan example

Gym A charges a \$20 sign-up fee plus \$30 per month. Gym B charges no fee and \$40 per month. When do they cost the same?

1. Let $m$ be months and $C$ the total cost. Gym A: $C=30m+20$. Gym B: $C=40m$.
2. Substitute: $40m=30m+20$.
3. Subtract $30m$: $10m=20$, so $m=2$.
4. Cost: $C=40(2)=80$.

Answer: at 2 months both cost \$80. After that, Gym A is cheaper. On the TI-30XS you can check by pressing 40 × 2 and 30 × 2 + 20.

### Choosing a phone plan

Plan X is \$25 a month plus \$5 per gigabyte. Plan Y is \$45 a month with unlimited data. Set $25+5g=45$, so $5g=20$ and $g=4$. If you use less than 4 GB a month, Plan X is cheaper. If you use more, Plan Y is cheaper.

### Methods and outcomes

| Situation | Graph | Algebra result | Solutions |
|---|---|---|---|
| Different slopes | Lines cross | $x=$ a number | One |
| Same slope, different intercept | Parallel | False, like $0=5$ | None |
| Same line | Lines coincide | True, like $0=0$ | Infinitely many |

| Method | Best when |
|---|---|
| Substitution | A variable is already alone |
| Elimination | Both are in $ax+by=c$ form |
| Graphing | You want a picture or a quick estimate |

### Common mistakes

- **Giving only $x$.** The solution is a pair $(x,y)$. Always find both.
- **Not multiplying every term.** When you scale an equation, multiply both sides, including the number on the right.
- **Sign errors when subtracting.** Subtracting $-3y$ gives $+3y$. Adding opposite coefficients avoids this.
- **Checking in only one equation.** Check in both.
- **Thinking $0=5$ means the answer is 0.** A false statement means no solution.
- **Mixing up the variables in word problems.** Write what each letter means first.

### Remember

The solution of a system is the point that satisfies both equations, which is where the lines cross. Solving can give one point, no point ($0=5$ type), or infinitely many ($0=0$ type).

### Recap

- A solution of a system is an $(x,y)$ pair that makes both equations true.
- Substitution: solve for one variable, plug into the other equation.
- Elimination: make coefficients opposite, add, solve.
- Graphing: draw both lines and read the crossing point, then check it.
- One solution means crossing lines, no solution means parallel lines, infinitely many means the same line.
- For word problems, define variables, write one equation per condition, solve, and interpret.

### Check your understanding

1. What is the solution of $x+y=7$ and $x-y=3$?

   **A. $(5,2)$** (correct)
   B. $(2,5)$
   C. $(4,3)$
   D. $(10,4)$

   *Why:* Adding gives $2x=10$, so $x=5$, then $y=2$. The pair $(2,5)$ swaps the values and fails $x-y=3$.

2. Solve $y=3x$ and $x+y=12$. What is $y$?

   **A. $9$** (correct)
   B. $3$
   C. $4$
   D. $12$

   *Why:* Substitute: $x+3x=12$, so $x=3$ and $y=9$. The value 3 is $x$, not $y$.

3. Elimination on a system gives $0=6$. What does this tell you?

   **A. The lines are parallel and there is no solution** (correct)
   B. The solution is $x=0$
   C. There are infinitely many solutions
   D. The lines cross at $(0,6)$

   *Why:* A false statement means the equations contradict each other, so the lines are parallel. A true statement like $0=0$ would give infinitely many solutions.

4. How many solutions do $y=2x+3$ and $2y=4x+6$ have?

   **A. Infinitely many** (correct)
   B. One
   C. None
   D. Two

   *Why:* Dividing the second equation by 2 gives $y=2x+3$, the same line. Equal slopes alone would not be enough, but the intercepts match too.

5. Line 1 is $y=x+2$ and line 2 is $y=-2x+8$. Where do they cross?

   **A. $(2,4)$** (correct)
   B. $(4,2)$
   C. $(0,2)$
   D. $(0,8)$

   *Why:* Set $x+2=-2x+8$, so $3x=6$ and $x=2$, $y=4$. The pair $(4,2)$ swaps the coordinates.

6. Plan A costs $\$10+\$2$ per visit. Plan B costs $\$4$ per visit. After how many visits do they cost the same?

   **A. $5$** (correct)
   B. $10$
   C. $3$
   D. $2$

   *Why:* Set $10+2v=4v$, so $10=2v$ and $v=5$. The value 10 is the fee, not the number of visits.

---

## 1.3 🧮 Evaluating Functions in Any Form

*You will be able to find outputs like f(3) from a formula, table, graph, or words, including piecewise rules, and explain what they mean.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 5.7 Functions, https://openstax.org/books/contemporary-mathematics/pages/5-7-functions  
Hand corrections: 3 (TI-30XS: e^x is 2nd + LN; explanation contradicted itself; misconceptions matched to their options)

**Terms**

- **Function**: A rule that gives each input exactly one output.
- **Domain**: The set of all allowed inputs.
- **Range**: The set of outputs the function actually produces.
- **Vertical Line Test**: A graph is a function if no vertical line touches it more than once.
- **f(a)**: The output of the function f when the input is a.
- **Piecewise function**: A function that uses different formulas on different intervals of inputs.
- **Intercept**: A point where a graph crosses an axis; the y-intercept is the output when the input is 0.

### What is a function?

A **function** takes an input $x$ and gives exactly one output $y$. The set of allowed inputs is the **domain**. The set of outputs is the **range**.

The same input can never give two different outputs. Two different inputs may give the same output, and that is fine.

**Vertical Line Test** for a graph:
1. Imagine a vertical line at any $x$ value.
2. If every such line touches the graph at most once, it is a function.
3. If some vertical line touches it twice, it is not a function.

A circle fails the test. A line that is not vertical passes.

### Evaluating f(a) and solving f(x) = c

The notation $f(a)$ means the output when the input is $a$. It does not mean $f$ times $a$.

To evaluate:
1. Replace every $x$ with the input, inside parentheses.
2. Do the arithmetic in the usual order.

Parentheses matter with negatives. For $f(x)=x^2$, $f(-3)=(-3)^2=9$, not $-9$.

To solve $f(x)=c$ (find the input for a given output):
1. Set the formula equal to $c$.
2. Solve for $x$.
3. Check that each answer is in the domain.

**Calculator (TI-30XS):** for $\sqrt{49}$ press 2nd, $x^2$, 49, ENTER. For $2^5$ press 2, ^, 5, ENTER. For $\log(1000)$ press LOG, 1000, ENTER. For $\ln(e^2)$ press LN, then 2nd, LN (the $e^x$ key), 2, ENTER. Always close brackets.

### Evaluate and solve with a formula

Let $f(x)=2x^2-3x+1$.

**Find $f(-2)$.**
1. Substitute: $2(-2)^2-3(-2)+1$.
2. Square first: $2(4)+6+1$.
3. Add: $8+6+1=15$.

So $f(-2)=15$.

**Solve $f(x)=6$.**
1. $2x^2-3x+1=6$, so $2x^2-3x-5=0$.
2. Factor: $(2x-5)(x+1)=0$.
3. $x=\tfrac52$ or $x=-1$.

Both are allowed since the domain is all real numbers.

### Radical, exponential, log outputs

Let $g(x)=3\cdot 2^x+\log(x)$. Find $g(10)$.
1. $2^{10}=1024$ (keys: 2, ^, 10, ENTER).
2. $3\cdot1024=3072$.
3. $\log(10)=1$.
4. $g(10)=3072+1=3073$.

### Reading tables and graphs

**Table:** find the input in the x column and read the output beside it.

**Graph:** to find $f(a)$:
1. Find $x=a$ on the horizontal axis.
2. Go straight up or down to the curve.
3. Read the height on the vertical axis.

If the point is between grid lines, estimate to the nearest reasonable value, such as 3.5. A **verbal rule** works the same way: "double the input, then subtract 1" means $f(x)=2x-1$.

To find which input gives a certain output, go the other way: start at the height, move across to the curve, then read the $x$ value.

### Table lookup

Table: $x=1,2,3,4$ gives $f(x)=5,8,13,20$.
1. $f(3)$: find 3 in the x row. The output is 13.
2. For $f(x)=8$: find 8 in the output row. The input is $x=2$.
3. $f(4)-f(1)=20-5=15$.

### Piecewise functions

A **piecewise function** uses different formulas for different intervals of inputs.

To evaluate:
1. Look at the input.
2. Find which interval it belongs to. Watch $<$ versus $\le$.
3. Use only that formula.

Tiered rates, such as a phone plan with a different price after some amount, are piecewise.

### Piecewise evaluation

$$h(x)=\begin{cases}x+4 & x<2\\ 3x-1 & x\ge 2\end{cases}$$
Find $h(1)$, $h(2)$, $h(5)$.
1. $1<2$, so $h(1)=1+4=5$.
2. $2\ge2$, so $h(2)=3(2)-1=5$.
3. $5\ge2$, so $h(5)=3(5)-1=14$.

### Meaning in context

In a real situation, the input is the quantity you choose or start with. The output is the result. Always name both and give units.

Example: $f(3)=40$ with $f(t)$ = miles driven after $t$ hours means: after 3 hours, the car has driven 40 miles.

The y-intercept is the output when the input is 0, the starting amount. Where a graph goes up, the output increases as the input grows. Where it goes down, the output decreases.

### A tiered electric bill

A utility charges $\$0.10$ per kWh for the first 500 kWh and $\$0.15$ for each kWh after that. The bill is $C(x)=0.10x$ for $x\le500$ and $C(x)=50+0.15(x-500)$ for $x>500$. For 700 kWh: $700>500$, so $C(700)=50+0.15(200)=80$. The bill is $\$80$. So $C(700)=80$ means using 700 kWh costs $\$80$.

### Forms of a function

| Form | How to find f(a) | Watch for |
|---|---|---|
| Formula | Substitute $a$ for $x$ | Parentheses with negatives |
| Table | Find $a$ in the input column | Use the right column |
| Graph | Go to $x=a$, read the height | Estimates between gridlines |
| Words | Turn the rule into steps | Order of steps |
| Piecewise | Pick the interval, then use that formula | $<$ versus $\le$ |

### Common mistakes

- **$f(-3)$ for $x^2$ gives $-9$.** Wrong: the whole $-3$ is squared. Write $(-3)^2$.
- **Reading $f(3)$ as $f\cdot3$.** It means the output at input 3.
- **Using the wrong piece.** Check the interval first, including the endpoints.
- **Mixing up input and output when reading a graph.** Input is horizontal, output is vertical.
- **Calling a sideways parabola a function.** It fails the Vertical Line Test.
- **Leaving out units** when explaining $f(3)=40$.

### Remember

A function gives exactly one output for each input, and $f(a)$ is that output. Find it by substituting, looking up, or reading a graph, using the right piece for a piecewise rule, and always say what it means with units.

### Recap

- A function gives one output per input; the Vertical Line Test checks a graph.
- To find $f(a)$, replace $x$ with $a$ in parentheses.
- To solve $f(x)=c$, set the formula equal to $c$, solve, and check the domain.
- Tables and graphs give outputs by lookup; estimate between gridlines.
- Piecewise: choose the interval first.
- $f(3)=40$ is read as a sentence with units.
- The TI-30XS evaluates roots, powers, log, and ln.

### Check your understanding

1. Which description shows a graph that is NOT a function of $x$?

   **A. A vertical line touches the graph at two points** (correct)
   B. Every vertical line touches the graph at one point
   C. A horizontal line touches the graph at two points
   D. The graph is a straight slanted line

   *Why:* If a vertical line meets the graph twice, one input has two outputs, so it is not a function. A horizontal line touching twice is fine, because two inputs may share an output.

2. If $f(x)=x^2-2x$, what is $f(-3)$?

   **A. $15$** (correct)
   B. $3$
   C. $-3$
   D. $-15$

   *Why:* $(-3)^2-2(-3)=9+6=15$. Treating $(-3)^2$ as $-9$ gives $-9+6=-3$, and working out $9-6$ instead of $9+6$ gives $3$.

3. For $f(x)=3x-4$, which input gives $f(x)=11$?

   **A. $5$** (correct)
   B. $7$
   C. $29$
   D. $\tfrac73$

   *Why:* $3x-4=11$ gives $3x=15$, so $x=5$. Choosing 29 means you evaluated $f(11)$ instead.

4. A table gives $f(1)=5$, $f(2)=8$, $f(3)=13$, $f(4)=20$. What is $f(3)-f(2)$?

   **A. $5$** (correct)
   B. $3$
   C. $13$
   D. $8$

   *Why:* $f(3)=13$ and $f(2)=8$, so the difference is $5$. Choosing 3 uses the inputs instead of the outputs.

5. $h(x)=x+4$ if $x<2$, and $h(x)=3x-1$ if $x\ge2$. What is $h(2)$?

   **A. $5$** (correct)
   B. $6$
   C. $4$
   D. $7$

   *Why:* Since $2\ge2$, use $3x-1$: $3(2)-1=5$. Using $x+4$ gives 6, but 2 is not less than 2.

6. $C(m)$ is the cost in dollars of a taxi ride of $m$ miles, and $C(6)=21$. What does this mean?

   **A. A 6-mile ride costs $\$21$** (correct)
   B. A 21-mile ride costs $\$6$
   C. Each mile costs $\$21$
   D. The ride lasts 6 minutes

   *Why:* The input 6 is miles and the output 21 is dollars. Option two swaps input and output.

---

## 1.4 📈 Formulas, Tables, Graphs and Words

*Match a function's formula, table, graph and description, read intercepts and rising or falling parts, and explain them in context.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 5.7 Functions, https://openstax.org/books/contemporary-mathematics/pages/5-7-functions; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 5.8 Graphing Functions, https://openstax.org/books/contemporary-mathematics/pages/5-8-graphing-functions  

**Terms**

- **Linear function**: A function whose graph is a straight line, written $f(x)=mx+b$.
- **Exponential function**: A function like $f(x)=a\cdot b^x$ where the input is in the exponent, giving growth if $b>1$ and decay if $0<b<1$.
- **Piecewise function**: A function made of different formulas on different input intervals.
- **End behavior**: What the graph does as $x$ gets very large or very negative.
- **y-intercept**: The point where the graph crosses the y-axis, found by computing $f(0)$.
- **x-intercept**: A point where the graph meets the x-axis, found by solving $f(x)=0$.
- **Local maximum or minimum**: A peak or valley of the graph: the highest or lowest output among nearby inputs.
- **Increasing / decreasing**: A function is increasing on an interval if the graph rises left to right, and decreasing if it falls.
- **Input and output**: The input is the quantity you choose or plug in; the output is the quantity the function gives back.

### Shapes of basic graphs

A graph shows every input $x$ (across) with its output $f(x)$ (up). Each function type has a typical shape.

- Linear, $f(x)=mx+b$: a straight line. Slope $m$ is positive if it rises, negative if it falls. $b$ is where it crosses the y-axis.
- Quadratic (parabola), $f(x)=ax^2+bx+c$: a U shape if $a>0$, an upside-down U if $a<0$.
- Cubic, like $x^3$: an S shape that goes down on one end and up on the other.
- Square root, $\sqrt{x}$: starts at a point and curves gently upward to the right. It stops on the left.
- Exponential, $a\cdot b^x$: with $b>1$ it grows faster and faster; with $0<b<1$ it decays toward the x-axis but never touches it. It crosses the y-axis at $a$.
- Logarithmic, $\log x$: rises slowly, is only defined for $x>0$, and has a vertical wall at the y-axis. It crosses the x-axis at $x=1$.
- Piecewise: separate pieces, each with its own formula. An open dot means the endpoint is not included; a closed dot means it is. Pieces may join or jump.

### Matching forms

To match a formula, table and graph, do not guess. Test a few things.

1. Compute $f(0)$ and one or two other values from the formula.
2. Check those points in the table or on the graph.
3. Check the pattern: equal steps in $x$ with equal changes in $y$ means linear. Equal steps in $x$ with outputs multiplied by the same number means exponential.
4. Check end behavior: where does the graph go far left and far right?

One wrong point rules out a match. Words match too: "starts at 50 and loses 10% each year" means exponential decay with $a=50$, $b=0.9$.

### Which table matches?

Which table matches $f(x)=2\cdot 3^x$?

Table A: $x=0,1,2$ gives $y=2,5,8$.
Table B: $x=0,1,2$ gives $y=2,6,18$.

Step 1: $f(0)=2\cdot 1=2$. Both agree.
Step 2: $f(1)=2\cdot 3=6$. Table A says 5, so A fails.
Step 3: $f(2)=2\cdot 9=18$. Table B matches.

Answer: Table B. Its outputs are multiplied by 3 each step, the sign of exponential growth. Table A adds 3 each time, which is linear.

### Intercepts

The y-intercept is where the graph crosses the y-axis. Here $x=0$, so compute $f(0)$. A function has at most one.

An x-intercept is where the graph touches the x-axis. Here $f(x)=0$, so set the formula equal to 0 and solve. These $x$ values are called real zeros. A function can have none, one, or many.

Steps: 1. For y, substitute $x=0$. 2. For x, set $f(x)=0$ and solve.

### Finding intercepts

Find the intercepts of $f(x)=x^2-x-6$.

Step 1: $f(0)=-6$. The y-intercept is $(0,-6)$.
Step 2: Solve $x^2-x-6=0$. Factor: $(x-3)(x+2)=0$.
Step 3: $x=3$ or $x=-2$.

Answer: y-intercept $(0,-6)$; x-intercepts $(3,0)$ and $(-2,0)$.

### Increasing, decreasing and extrema

Read a graph from left to right. If it goes up, the function is increasing there. If it goes down, it is decreasing. Formally, increasing means $f(a)<f(b)$ whenever $a<b$ in the interval; decreasing means $f(a)>f(b)$.

A local maximum is a peak: the graph goes up, then down. A local minimum is a valley: down, then up. Give intervals using $x$ values, not $y$ values.

### Reading a parabola

For $f(x)=(x-2)^2+1$, find the minimum and where it increases or decreases.

Step 1: A square is never negative, so the smallest value is when $(x-2)^2=0$, at $x=2$.
Step 2: Then $f(2)=1$. The local (and lowest) minimum is $1$ at $x=2$.
Step 3: Check: $f(1)=2$, $f(2)=1$, $f(3)=2$. It falls then rises.

Answer: decreasing for $x<2$, increasing for $x>2$.

### Meaning in context

In a real problem, say what the input and output are, with units. Write $f(3)=40$ as: "when the input (3 units) is used, the output is 40 units."

- The y-intercept is the output at input 0: the starting amount.
- An x-intercept is the input where the output is 0.
- Increasing means the output grows as the input grows; decreasing means it shrinks.
- A peak is the greatest value reached, such as the highest height.

### Context example

$h(t)=-16t^2+64t$ gives a ball's height in feet after $t$ seconds. Interpret $h(1)=48$ and the x-intercepts.

Step 1: $h(1)=-16+64=48$. After 1 second the ball is 48 feet high.
Step 2: Solve $-16t(t-4)=0$, so $t=0$ or $t=4$.
Step 3: $t=0$ is the launch, and $t=4$ is when it lands.

Answer: the ball is 48 ft high at 1 s, and it is in the air from 0 to 4 s. The graph rises until $t=2$ (the peak, $h(2)=64$ ft), then falls.

### A phone plan

A plan costs $C(g)=20+5g$ dollars for $g$ gigabytes of data. The graph is a rising line. The y-intercept $C(0)=20$ means you pay $\$20$ with no data used. The slope 5 means each extra gigabyte adds $\$5$. $C(4)=40$ means 4 GB costs $\$40$. The line is increasing because more data always costs more.

### Function types at a glance

| Type | Example | Shape | Table clue |
|---|---|---|---|
| Linear | $2x+1$ | Straight line | Same change in $y$ each step |
| Quadratic | $x^2$ | U shape | Changes in $y$ keep changing, symmetric |
| Cubic | $x^3$ | S shape | Ends go opposite ways |
| Square root | $\sqrt{x}$ | Half-curve to the right | Starts at one point, slows |
| Exponential | $2^x$ | Fast rise or fall to axis | $y$ multiplied each step |
| Logarithmic | $\log x$ | Slow rise, wall at $x=0$ | Only $x>0$ |
| Piecewise | different rules | Joined or broken pieces | Rule changes at a cutoff |

### Common mistakes

- Mixing up intercepts: the y-intercept uses $x=0$; x-intercepts use $f(x)=0$. Always say which variable you set.
- Matching on one point only. Several graphs can share a point, so check at least two.
- Calling an exponential graph linear because it rises. Check whether outputs are multiplied or added.
- Giving increasing intervals in $y$ values. Intervals use $x$ values.
- Reading the graph right to left, which reverses rising and falling.
- Leaving out units when interpreting $f(3)=40$.

### Key idea

Each function type has a recognizable shape, and you match forms by testing a few points, the intercepts and the growth pattern. In context, always name the input, the output and their units.

### Summary

- Know the shapes: line, parabola, cubic, square root, exponential, logarithmic, piecewise.
- Match forms by testing $f(0)$, a few values, growth pattern and end behavior.
- y-intercept: $f(0)$. x-intercepts: solve $f(x)=0$.
- Read left to right: rising is increasing, falling is decreasing; peaks and valleys are local extrema.
- Interpret $f(a)=b$ with units, and read intercepts and trends in context.

### Check your understanding

1. Which function has a graph that starts high on the left, falls quickly, then flattens toward the x-axis without touching it?

   **A. $f(x)=5\cdot 0.5^x$** (correct)
   B. $f(x)=5\cdot 2^x$
   C. $f(x)=\sqrt{x}$
   D. $f(x)=5-x$

   *Why:* A base between 0 and 1 gives exponential decay, which approaches the x-axis. $5\cdot 2^x$ is growth, which rises instead.

2. A table shows $x=0,1,2,3$ with $y=4,7,10,13$. Which formula matches?

   **A. $f(x)=3x+4$** (correct)
   B. $f(x)=4\cdot 3^x$
   C. $f(x)=4x+3$
   D. $f(x)=x^2+4$

   *Why:* Outputs rise by 3 each step and start at 4, so $f(x)=3x+4$. $4\cdot 3^x$ would give 12 at $x=1$.

3. What are the x-intercepts of $f(x)=x^2-9$?

   **A. $x=3$ and $x=-3$** (correct)
   B. $x=-9$
   C. $x=9$ and $x=-9$
   D. $x=3$ only

   *Why:* Set $x^2-9=0$, so $x^2=9$ and $x=\pm3$. Choosing $-9$ confuses the x-intercepts with the y-intercept $f(0)=-9$.

4. A graph falls from $x=-3$ to $x=1$, then rises from $x=1$ to $x=5$. Which statement is correct?

   **A. Local minimum at $x=1$; increasing on $1<x<5$** (correct)
   B. Local maximum at $x=1$; increasing on $-3<x<1$
   C. Local minimum at $x=1$; increasing on $-3<x<1$
   D. Local maximum at $x=5$; decreasing on $1<x<5$

   *Why:* Down then up makes a valley (minimum) at $x=1$, and it rises on $1<x<5$. The third option has the correct minimum but reverses the direction of travel.

5. $C(d)$ is the cost in dollars of renting a car for $d$ days, and $C(3)=135$. What does this mean?

   **A. Renting for 3 days costs $\$135$** (correct)
   B. Renting for 135 days costs $\$3$
   C. The cost rises $\$135$ per day
   D. The rental costs $\$45$ per day for 3 days

   *Why:* The input $3$ is days and the output $135$ is dollars. The last option's $\$45$ is a result of dividing, not what the statement says.

---

## 1.5 🧮 Solving Quadratic, Exponential, Log and Radical Equations

*Solve quadratic, exponential, logarithmic and radical equations, reject extraneous answers, and read solutions from a graph.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 5.6 Quadratic Equations In One Variable with Applications, https://openstax.org/books/contemporary-mathematics/pages/5-6-quadratic-equations-in-one-variable-with-applications; OpenStax College Algebra 1e (CC BY 4.0), Section 6.6 Exponential and Logarithmic Equations; OpenStax College Algebra 1e (CC BY 4.0), Section 2.6 Other Types of Equations  

**Terms**

- **quadratic equation**: An equation that can be written as $ax^2+bx+c=0$ with $a\neq 0$.
- **quadratic formula**: The formula $x=\frac{-b\pm\sqrt{b^2-4ac}}{2a}$ that solves any quadratic equation.
- **exponential equation**: An equation where the unknown is in an exponent, such as $2^x=20$.
- **logarithm**: The exponent needed on a base to get a number: $\log_b M=y$ means $b^y=M$.
- **radical equation**: An equation with the unknown under a root sign, such as $\sqrt{x+2}=x$.
- **extraneous solution**: An answer that appears during solving but fails when put back into the original equation.
- **intersection**: A point where two graphs meet; its x-value solves $f(x)=g(x)$.

### Quadratic equations

A quadratic equation has the form $ax^2+bx+c=0$. Get everything on one side first. There are four methods.

1. Factoring: write the side as a product, then set each factor to 0.
2. Square root property: if $x^2=k$, then $x=\pm\sqrt{k}$. Use it when there is no $x$ term, or for $(x+h)^2=k$.
3. Completing the square: add $\left(\frac{b}{2}\right)^2$ to both sides of $x^2+bx=c$ to make a perfect square, then use the square root property.
4. Quadratic formula: works for every quadratic.
$$x=\frac{-b\pm\sqrt{b^2-4ac}}{2a}$$
The part $b^2-4ac$ is under the root. If it is positive there are two real answers, if 0 there is one, and if negative there are no real answers.

### Factoring and the formula

Solve $x^2-5x+6=0$. Find two numbers that multiply to 6 and add to $-5$: $-2$ and $-3$. So $(x-2)(x-3)=0$, giving $x=2$ or $x=3$.

Now solve $2x^2+3x-4=0$ with the formula. Here $a=2$, $b=3$, $c=-4$.
Step 1: $b^2-4ac=9-4(2)(-4)=9+32=41$.
Step 2: $x=\frac{-3\pm\sqrt{41}}{4}$.
Step 3: $\sqrt{41}\approx 6.403$, so $x\approx 0.851$ or $x\approx -2.351$.
On the TI-30XS, type (-3+√(41))÷4 and press enter, then change + to -. Use parentheses around the whole top.

### Exponential equations

An exponential equation has the unknown in the exponent.

1. If both sides have the same base, set the exponents equal: $b^u=b^v$ means $u=v$.
2. If the bases differ, take the natural log (ln) of both sides.
3. Use the rule $\ln(a^u)=u\ln a$ to bring the exponent down.
4. Divide to isolate the variable.
First isolate the power by itself if needed, such as dividing both sides by a number in front.

### Time for money to double

Money grows by $5\%$ a year. Solve $1.05^t=2$.
Step 1: $\ln(1.05^t)=\ln 2$.
Step 2: $t\ln 1.05=\ln 2$.
Step 3: $t=\frac{\ln 2}{\ln 1.05}$.
Step 4: Keys: ln(2) ÷ ln(1.05) enter, giving $t\approx 14.21$ years.

Same base example: $3^{2x-1}=3^5$ gives $2x-1=5$, so $x=3$.

### Logarithmic equations

A log equation has the unknown inside a log.

1. Condense logs into one: $\log a+\log b=\log(ab)$, $\log a-\log b=\log\frac{a}{b}$, and $n\log a=\log a^n$.
2. Convert to exponential form: $\log_b M=y$ means $b^y=M$. (If no base is written, it is 10.)
3. Solve the resulting equation.
4. Check each answer. A log only accepts positive inputs, so reject any answer that makes an argument 0 or negative.

### Condense, convert, check

Solve $\log x+\log(x-3)=1$.
Step 1: $\log[x(x-3)]=1$.
Step 2: $x(x-3)=10^1=10$.
Step 3: $x^2-3x-10=0$, so $(x-5)(x+2)=0$, giving $x=5$ or $x=-2$.
Step 4: $x=-2$ makes $\log(-2)$, which is not allowed. Reject it.
Step 5: $x=5$ gives $\log5+\log2=\log10=1$. Works.
Answer: $x=5$.

### Radical equations and extraneous solutions

A radical equation has the unknown under a root.

1. Get the radical alone on one side.
2. Raise both sides to the power that removes the root (square for a square root).
3. Solve the new equation.
4. Substitute every answer into the original equation.
Squaring can create fake answers, called extraneous solutions, because $(-3)^2=3^2$ even though $-3\ne3$. Keep only answers that work in the original. The same check applies to log equations.

### Check your roots

Solve $\sqrt{x+6}=x$.
Step 1: Square both sides: $x+6=x^2$.
Step 2: $x^2-x-6=0$, so $(x-3)(x+2)=0$, giving $x=3$ or $x=-2$.
Step 3: Check $x=3$: $\sqrt9=3$. True.
Step 4: Check $x=-2$: $\sqrt4=2$, but the right side is $-2$. False.
Answer: $x=3$ only; $-2$ is extraneous.

### Reading solutions from a graph

To solve $f(x)=c$, draw the horizontal line $y=c$ and find where the graph of $f$ crosses it. The x-values of those points are the solutions. To solve $f(x)=g(x)$, find where the two graphs cross and read the x-values. This works for lines, curves, radicals, exponentials, logs and piecewise graphs. Readings from a picture are approximate. Count every crossing, since there may be more than one. The y-value of a crossing is not the answer; the x-value is.

### Doubling an investment

You put money in an account earning $4\%$ a year, compounded yearly. When does it double? Solve $1.04^t=2$. Then $t=\frac{\ln2}{\ln1.04}\approx 17.67$. It doubles in about 17.7 years, so you would see it double during year 18.

### Which method to use

| Equation type | First move | Final check |
|---|---|---|
| Quadratic | Set equal to 0; factor or use formula | Optional |
| Exponential, same base | Equate exponents | Optional |
| Exponential, different bases | Take ln of both sides | Optional |
| Logarithmic | Condense, then write as exponent | Arguments must be positive |
| Radical | Isolate root, then square | Test in the original |
| Graph | Find crossings with $y=c$ or $g(x)$ | Read x-values |

### Common mistakes

- Using the quadratic formula before moving all terms to one side. Always write $=0$ first.
- Forgetting the $\pm$, which loses one answer.
- Writing $\ln(a^u)$ as $\ln a^u$ and then dividing wrongly. Bring the exponent down as a multiplier.
- Splitting $\ln 2/\ln 1.05$ into $\ln(2/1.05)$. These are different.
- Skipping the check after squaring or after solving a log equation.
- Squaring a side with several terms term by term. $(x+1)^2\ne x^2+1$.
- Reading the y-value of a crossing instead of the x-value.

### Remember

Each equation type has a standard first move: factor or use the formula, take logs, convert to exponents, or isolate and square. Always check answers in the original equation when roots or logs are involved.

### Recap

- Quadratics: factor, square root, complete the square, or use $x=\frac{-b\pm\sqrt{b^2-4ac}}{2a}$.
- Exponentials: same base, equate exponents; otherwise take ln and divide.
- Logs: condense, convert to exponential form, reject non-positive arguments.
- Radicals: isolate, square, solve, then test all answers.
- Extraneous answers fail the original equation and must be thrown out.
- Graphs: solutions are the x-values where graphs cross.

### Check your understanding

1. What are the solutions of $x^2-x-12=0$?

   **A. $x=4$ and $x=-3$** (correct)
   B. $x=-4$ and $x=3$
   C. $x=6$ and $x=-2$
   D. $x=12$ and $x=-1$

   *Why:* Factor: $(x-4)(x+3)=0$, so $x=4$ or $x=-3$. The option $-4$ and $3$ has the signs flipped, which would give $x^2+x-12$.

2. Solve $3^x=20$. Round to two decimals.

   **A. $2.73$** (correct)
   B. $6.67$
   C. $17.00$
   D. $1.30$

   *Why:* $x=\ln20/\ln3\approx 2.996/1.099=2.73$. Dividing 20 by 3 gives 6.67, which ignores the logarithm.

3. Solve $\log_2(x)+\log_2(x-2)=3$.

   **A. $x=4$** (correct)
   B. $x=-2$
   C. $x=5$
   D. $x=4$ and $x=-2$

   *Why:* $x(x-2)=8$, so $x^2-2x-8=0$, giving $x=4$ or $-2$. $x=-2$ makes the log argument negative, so only 4 works. The last option forgets this check.

4. Solve $\sqrt{2x+3}=5$.

   **A. $x=11$** (correct)
   B. $x=1$
   C. $x=4$
   D. $x=22$

   *Why:* Square both sides: $2x+3=25$, so $2x=22$ and $x=11$. Check: $\sqrt{25}=5$. Choosing 1 comes from not squaring the 5.

5. Solving $\sqrt{x+2}=x$ gives $x^2-x-2=0$. Which answer(s) work in the original equation?

   **A. $x=2$ only** (correct)
   B. $x=-1$ only
   C. $x=2$ and $x=-1$
   D. Neither works

   *Why:* The roots are 2 and $-1$. For 2: $\sqrt4=2$ true. For $-1$: $\sqrt1=1$, not $-1$, so it is extraneous.

6. The graph of $f$ crosses the line $y=4$ at the points $(-1,4)$ and $(3,4)$. What are the solutions of $f(x)=4$?

   **A. $x=-1$ and $x=3$** (correct)
   B. $x=4$
   C. $x=4$ and $x=4$
   D. $x=-1$ only

   *Why:* Solutions are the x-values of the crossings: $-1$ and $3$. The number 4 is the y-value, which is the option many pick.

---

## 1.6 🪞 Shifting and Reflecting Graphs

*Read an equation like f(x - 2) + 3 or -f(x) and describe, sketch and match the shifted or reflected graph.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 5.8 Graphing Functions, https://openstax.org/books/contemporary-mathematics/pages/5-8-graphing-functions; OpenStax College Algebra 1e (CC BY 4.0), Section 3.5 Transformation of Functions  
Hand corrections: 1 (x counts deliveries, not days)

**Terms**

- **translation (shift)**: A move of a whole graph up, down, left or right without changing its shape.
- **vertical shift**: A shift caused by adding a number k outside the function, as in f(x) + k.
- **horizontal shift**: A shift caused by changing x inside the function, as in f(x - h).
- **reflection**: A flip of a graph across an axis, like a mirror image.
- **reflection across the x-axis**: The flip given by -f(x), which changes every y-coordinate to its opposite.
- **reflection across the y-axis**: The flip given by f(-x), which changes every x-coordinate to its opposite.
- **combined transformation**: A graph change that uses a shift and a reflection together, such as -f(x - 2) + 3.

### Vertical and horizontal shifts

A **shift** (or translation) slides a graph without turning or stretching it. Every point moves the same distance in the same direction.

**Vertical shift:** $y=f(x)+k$ adds $k$ to every y-value.
1. If $k>0$, the graph moves up $k$ units.
2. If $k<0$, the graph moves down $|k|$ units.

**Horizontal shift:** $y=f(x-h)$ changes the x-value before the function sees it.
1. If $h>0$ (a minus sign inside), the graph moves right $h$ units.
2. If $h<0$ (a plus sign inside), the graph moves left $|h|$ units.

So $f(x-2)$ moves right 2, and $f(x+2)$ moves left 2. This feels backwards, but check it: for $f(x-2)$ to give the same output that $f$ gave at $x=0$, you need $x=2$. The point moved right.

### Shifting a parabola

Describe $y=(x+3)^2-4$ as a shift of $f(x)=x^2$.
1. Write it as $f(x+3)-4$.
2. $x+3$ inside means left 3.
3. $-4$ outside means down 4.
4. The vertex of $f$ is $(0,0)$. Move left 3 and down 4.

Answer: the vertex moves to $(-3,-4)$ and the shape is the same.

### Reflections across the axes

A **reflection** flips a graph like a mirror.

**Across the x-axis:** $y=-f(x)$. The minus sign is outside, so every y-value changes sign. A point $(a,b)$ becomes $(a,-b)$. Graph parts above the axis go below it.

**Across the y-axis:** $y=f(-x)$. The minus sign is inside, so every x-value changes sign. A point $(a,b)$ becomes $(-a,b)$. Left and right swap.

Tip: outside affects y (up/down). Inside affects x (left/right).

### Reflecting points

The graph of $f$ passes through $(2,5)$ and $(-1,3)$. Find the matching points on $-f(x)$ and $f(-x)$.
1. For $-f(x)$, change the sign of y: $(2,-5)$ and $(-1,-3)$.
2. For $f(-x)$, change the sign of x: $(-2,5)$ and $(1,3)$.

Answer: $-f(x)$ has $(2,-5),(-1,-3)$; $f(-x)$ has $(-2,5),(1,3)$.

### Combined shifts and reflections

To read an equation like $y=-f(x-2)+3$, find each part:
1. Inside, $x-2$: shift right 2.
2. Outside minus sign: reflect across the x-axis.
3. Outside $+3$: shift up 3.

A safe order for points: do the inside change on x, then the reflection, then add the outside shift. Apply it to a key point such as a vertex, then sketch the same shape from there. Only shifts and flips are used here, so the shape is never stretched.

Common shapes: a line (slope flips under $-f$), a parabola $x^2$ (opens up, or down after $-f$), the cubic $x^3$, the square root $\sqrt{x}$, absolute value $|x|$, and $1/x$.

### Matching an equation

Describe $y=-|x-2|+3$ using $f(x)=|x|$, whose vertex is $(0,0)$ and which opens upward.
1. Inside $x-2$: right 2.
2. Minus sign outside: flip across the x-axis, so it opens downward.
3. $+3$: up 3.
4. Vertex: $(0,0)\to(2,0)\to(2,0)\to(2,3)$.

Answer: an upside-down V with its peak at $(2,3)$.

### Square root with a y-axis flip

Describe $y=\sqrt{-x}+1$ using $f(x)=\sqrt{x}$, which starts at $(0,0)$ and goes right.
1. $-x$ inside: reflect across the y-axis, so the graph goes left.
2. $+1$: up 1.
3. Start point: $(0,0)\to(0,1)$.

Answer: a curve starting at $(0,1)$ and rising to the left.

### A delivery profit graph

A company's daily profit is $P(x)$ for $x$ deliveries. A new fixed bonus of \$50 a day gives $P(x)+50$: the graph moves up 50. If the same profit now takes 3 more deliveries to reach, the graph is $P(x-3)$: it moves right 3. If a chart showed costs as the opposite of profit, it would be $-P(x)$, flipped over the x-axis.

### Transformation rules

| Equation | Change | Points $(a,b)$ become |
|---|---|---|
| $f(x)+k$, $k>0$ | up $k$ | $(a,b+k)$ |
| $f(x)-k$, $k>0$ | down $k$ | $(a,b-k)$ |
| $f(x-h)$, $h>0$ | right $h$ | $(a+h,b)$ |
| $f(x+h)$, $h>0$ | left $h$ | $(a-h,b)$ |
| $-f(x)$ | flip over x-axis | $(a,-b)$ |
| $f(-x)$ | flip over y-axis | $(-a,b)$ |

### Common mistakes

- **Thinking $f(x+2)$ moves right.** A plus inside moves the graph left. Test with a vertex to check.
- **Mixing up the two flips.** Minus outside, $-f(x)$, flips up/down. Minus inside, $f(-x)$, flips left/right.
- **Applying the inside shift to y.** Numbers inside change x only; numbers outside change y only.
- **Forgetting that the flip changes the vertex y.** For $-f(x)+3$, flip first, then add 3. The vertex $(0,2)$ becomes $(0,-2)$ then $(0,1)$.
- **Stretching the graph.** Shifts and flips never change the shape.

### Remember

Changes outside the function act on y (up/down, flip over the x-axis); changes inside act on x in the opposite way you might expect (minus moves right, plus moves left, and $f(-x)$ flips over the y-axis). For combined changes, track one key point.

### Recap

- $f(x)+k$ moves the graph up (or down if $k<0$).
- $f(x-h)$ moves it right (or left if $h<0$).
- $-f(x)$ flips it across the x-axis: $(a,b)\to(a,-b)$.
- $f(-x)$ flips it across the y-axis: $(a,b)\to(-a,b)$.
- For combined equations, read the inside, the reflection, and the outside, then follow a key point.
- These moves keep the shape the same.

### Check your understanding

1. How does the graph of $y=f(x+4)-5$ compare with the graph of $y=f(x)$?

   **A. Left 4 and down 5** (correct)
   B. Right 4 and down 5
   C. Left 4 and up 5
   D. Right 4 and up 5

   *Why:* Plus 4 inside moves the graph left 4. Minus 5 outside moves it down 5. Right 4 is tempting because of the 4, but a plus inside means left.

2. The point $(3,-2)$ is on the graph of $y=f(x)$. Which point is on the graph of $y=f(-x)$?

   **A. $(-3,-2)$** (correct)
   B. $(3,2)$
   C. $(-3,2)$
   D. $(2,-3)$

   *Why:* Negating the inside changes only the x-coordinate, so $(3,-2)$ becomes $(-3,-2)$. $(3,2)$ is the point for $-f(x)$, which is the tempting mix-up.

3. The graph of $f(x)=x^2$ opens upward with its vertex at $(0,0)$. What does the graph of $y=-x^2$ look like?

   **A. Opens downward, vertex $(0,0)$** (correct)
   B. Opens upward, vertex $(0,0)$
   C. Opens upward, vertex $(0,-1)$
   D. Opens to the left, vertex $(0,0)$

   *Why:* The minus outside flips y-values across the x-axis, so the parabola opens downward. The vertex stays at the origin. A flip is not a shift, so the vertex does not move to $(0,-1)$.

4. The graph of $f(x)=|x|$ has its vertex at $(0,0)$. Where is the vertex of $y=-|x-2|+3$?

   **A. $(2,3)$** (correct)
   B. $(-2,3)$
   C. $(2,-3)$
   D. $(-2,-3)$

   *Why:* Inside $x-2$ moves right 2, and $+3$ moves up 3, giving $(2,3)$. The flip only turns the V upside down; the vertex stays on the axis of the flip. $(-2,3)$ comes from moving left wrongly.

5. Which equation moves the graph of $f$ right 1, reflects it across the x-axis, and moves it down 2?

   **A. $-f(x-1)-2$** (correct)
   B. $-f(x+1)-2$
   C. $-f(x-1)+2$
   D. $f(-x-1)-2$

   *Why:* Right 1 is $x-1$ inside, the x-axis flip is a minus outside, and down 2 is $-2$ outside. $-f(x+1)-2$ would move left instead.

6. The point $(4,1)$ is on $y=f(x)$. Which point is on $y=-f(x-2)+3$?

   **A. $(6,2)$** (correct)
   B. $(2,2)$
   C. $(6,4)$
   D. $(6,-2)$

   *Why:* Right 2 gives x = 6. Flip y: $1\to-1$. Add 3: $-1+3=2$. So $(6,2)$. $(6,4)$ forgets the flip.

---

## 1.7 🪞 Symmetry: x-axis, y-axis and Origin

*You will be able to test an equation or graph for x-axis, y-axis or origin symmetry, and use symmetry to find points and rule out answer choices.*  
Further reading: OpenStax College Algebra 1e (CC BY 4.0), Section 3.5 Transformation of Functions  

**Terms**

- **Even function**: A function where f(-x) = f(x) for every x, so its graph is symmetric about the y-axis.
- **Odd function**: A function where f(-x) = -f(x) for every x, so its graph is symmetric about the origin.
- **Symmetry**: A graph has symmetry when a flip or turn leaves it looking exactly the same.
- **Symmetry about the x-axis**: The graph is unchanged when flipped over the x-axis; (x, y) on it means (x, -y) is on it.
- **Symmetry about the origin**: The graph is unchanged when turned half a circle about (0, 0); (x, y) on it means (-x, -y) is on it.
- **Mirror-image point**: The matching point you get by reflecting a point across an axis or through the origin.

### Even and odd functions

A graph has **symmetry** if a flip or turn leaves it looking the same. Two kinds come from functions.

An **even function** satisfies $f(-x)=f(x)$. Its graph is a mirror image across the y-axis. An **odd function** satisfies $f(-x)=-f(x)$. Its graph looks the same after a half-turn about the origin.

To test a function:
1. Write $f(-x)$ by replacing every $x$ with $(-x)$. Use parentheses.
2. Simplify.
3. If you get $f(x)$, it is even. If you get $-f(x)$, it is odd. Otherwise it is neither.

Most functions are neither even nor odd.

### Test three functions

Test $f(x)=x^2+3$, $g(x)=x^3-x$ and $h(x)=x^2+x$.

1. $f(-x)=(-x)^2+3=x^2+3=f(x)$. So $f$ is even.
2. $g(-x)=(-x)^3-(-x)=-x^3+x=-(x^3-x)=-g(x)$. So $g$ is odd.
3. $h(-x)=x^2-x$. This is not $h(x)$, and $-h(x)=-x^2-x$ is not it either. So $h$ is neither.

Answer: $f$ even, $g$ odd, $h$ neither.

### Testing equations for symmetry

Now use equations in $x$ and $y$, not only functions. Replace the variables and see if the equation stays the same.

1. **x-axis symmetry:** replace $y$ with $-y$. Same equation? Then yes.
2. **y-axis symmetry:** replace $x$ with $-x$. Same equation? Then yes.
3. **Origin symmetry:** replace both, $x$ with $-x$ and $y$ with $-y$. Same equation? Then yes.

On a graph, look for a mirror across the x-axis (top matches bottom), across the y-axis (left matches right), or a half-turn match through the origin.

A function graph can have x-axis symmetry only in a special case: $y=0$. Otherwise a point $(x,y)$ and $(x,-y)$ would give one input two outputs. A sideways parabola such as $x=y^2$ is symmetric about the x-axis, but it is not a function.

### Test an equation

Test $x=y^2-4$ and $xy=6$.

For $x=y^2-4$:
1. Replace $y$ with $-y$: $x=(-y)^2-4=y^2-4$. Unchanged, so x-axis symmetry.
2. Replace $x$ with $-x$: $-x=y^2-4$. Changed, so no y-axis symmetry.
3. Replace both: $-x=y^2-4$. Changed, so no origin symmetry.

For $xy=6$:
1. $y\to -y$ gives $-xy=6$. Changed.
2. $x\to -x$ gives $-xy=6$. Changed.
3. Both: $(-x)(-y)=xy=6$. Unchanged, so origin symmetry only.

Answer: $x=y^2-4$ has x-axis symmetry; $xy=6$ has origin symmetry.

### Using symmetry to find points and rule out choices

A **mirror-image point** is the matching point forced by a symmetry.

1. x-axis symmetry: $(a,b)$ gives $(a,-b)$.
2. y-axis symmetry: $(a,b)$ gives $(-a,b)$.
3. Origin symmetry: $(a,b)$ gives $(-a,-b)$.

If a graph has two of the three symmetries, it has the third too.

To rule out answer choices, check each graph or table against the symmetry. If the graph is symmetric about the y-axis and a choice has $(2,5)$ but not $(-2,5)$, remove that choice.

### Find missing points

A graph is symmetric about the origin and contains $(3,-2)$ and $(-1,4)$. Find two more points.

1. Change both signs of $(3,-2)$: $(-3,2)$.
2. Change both signs of $(-1,4)$: $(1,-4)$.

Answer: $(-3,2)$ and $(1,-4)$ are on the graph.

### Checking a table of data

A designer says a logo outline is symmetric about the y-axis. The table lists $(2,7)$, $(-2,7)$, $(5,1)$ and $(-5,-1)$. The pair $(5,1)$ and $(-5,-1)$ would need $(-5,1)$ for y-axis symmetry. So the last point is an error, and it should be $(-5,1)$.

### Symmetry at a glance

| Symmetry | Test | Point rule | Function example |
|---|---|---|---|
| x-axis | replace $y$ with $-y$ | $(a,b)\to(a,-b)$ | none, except $y=0$ |
| y-axis (even) | $f(-x)=f(x)$ | $(a,b)\to(-a,b)$ | $x^2$ |
| origin (odd) | $f(-x)=-f(x)$ | $(a,b)\to(-a,-b)$ | $x^3$ |

### Common mistakes

- **Calling $x^2+x$ even.** It has an even part and an odd part. Check the whole $f(-x)$, which is neither.
- **Forgetting parentheses.** $(-x)^2=x^2$, but $-x^2$ is different. Always write $(-x)$.
- **Thinking odd means odd powers only.** $x^3+1$ is not odd, since $f(-x)=-x^3+1$. A constant breaks it.
- **Mixing up the point rules.** y-axis symmetry flips only the x sign; x-axis symmetry flips only the y sign.
- **Testing only one point.** Symmetry must hold for every point, not just one pair.

### Remember

Replace $x$ with $-x$ for the y-axis, $y$ with $-y$ for the x-axis, and both for the origin; if the equation is unchanged, the symmetry holds. Then each point $(a,b)$ gives a mirror partner you can use to find points or reject choices.

### Recap

- Even: $f(-x)=f(x)$, y-axis symmetry.
- Odd: $f(-x)=-f(x)$, origin symmetry.
- Most functions are neither.
- Equation tests: $y\to-y$ for x-axis, $x\to-x$ for y-axis, both for origin.
- A function graph has x-axis symmetry only when $y=0$.
- Mirror points: $(a,-b)$, $(-a,b)$, $(-a,-b)$.
- Use these to find missing points and eliminate choices.

### Check your understanding

1. Which statement is true about $f(x)=x^3+2x$?

   **A. It is odd, because $f(-x)=-f(x)$** (correct)
   B. It is even, because $f(-x)=f(x)$
   C. It is neither, because it has two terms
   D. It is even, because it has a $2x$ term

   *Why:* $f(-x)=(-x)^3+2(-x)=-x^3-2x=-f(x)$, so it is odd. It is not even, since the signs all change.

2. Which equation has y-axis symmetry?

   **A. $y=x^2-5$** (correct)
   B. $y=x^3$
   C. $x=y^2$
   D. $y=x+1$

   *Why:* Replacing $x$ with $-x$ in $y=x^2-5$ gives the same equation. $y=x^3$ changes to $y=-x^3$, so it is not y-axis symmetric.

3. The equation $x^2+y^2=9$ has which symmetry?

   A. x-axis only
   B. Origin only
   C. y-axis only
   **D. x-axis, y-axis and origin** (correct)

   *Why:* Replacing $x$ with $-x$, $y$ with $-y$, or both leaves the equation unchanged, so all three hold. Choosing one only means you stopped after one test.

4. A graph is symmetric about the y-axis and contains $(4,-3)$. Which point must also be on it?

   A. $(-4,3)$
   B. $(4,3)$
   C. $(-3,4)$
   **D. $(-4,-3)$** (correct)

   *Why:* For y-axis symmetry only the x sign changes, giving $(-4,-3)$. $(-4,3)$ would come from origin symmetry.

5. A graph is symmetric about the origin and contains $(2,5)$. Which graph feature could rule out a choice?

   **A. It lacks the point $(-2,-5)$** (correct)
   B. It lacks the point $(-2,5)$
   C. It lacks the point $(2,-5)$
   D. It lacks the point $(5,2)$

   *Why:* Origin symmetry requires $(-2,-5)$, so a graph without it cannot match. The other points are not required by origin symmetry.

---

## 1.8 📈 Linear and Exponential Growth Models

*Tell linear from exponential change, write and use growth and decay models, and decide which quantity becomes larger over time.*  
Further reading: OpenStax College Algebra 1e (CC BY 4.0), Section 6.7 Exponential and Logarithmic Models  
Hand corrections: 9 (18000(0.88)^4 = 10794.52; 18000(0.88)^4 = 10794.52; 300(1.1)^24 = 2954.92; matches the corrected option; ...)

**Terms**

- **Linear change**: Change in which the same amount is added at every step.
- **Exponential change**: Change in which the amount is multiplied by the same factor at every step.
- **Growth factor**: The number b you multiply by each step in y = a·b^t; for a rate r it is 1 + r (growth) or 1 - r (decay).
- **Exponential decay**: Exponential change with a factor between 0 and 1, so the amount shrinks.
- **Continuous compounding**: Interest added constantly, giving A = Pe^(rt), where e is about 2.71828.
- **Half-life**: The time it takes a decaying amount to fall to half its size.
- **Doubling time**: The time it takes a growing amount to become twice as large.
- **Natural logarithm**: The function ln x, which undoes e^x: ln(e^x) = x.
- **Crossover point**: The time when two models give equal values, after which one stays larger.

### Adding versus multiplying

**Linear change** adds the same amount each step. **Exponential change** multiplies by the same factor each step.

How to tell them apart:
1. Table: subtract neighbouring outputs. Same difference every time means linear. Divide neighbouring outputs. Same ratio every time means exponential.
2. Graph: linear is a straight line. Exponential is a curve that bends upward (growth) or flattens toward zero (decay).
3. Formula: $y=mt+b$ is linear. $y=a\cdot b^t$ is exponential, with the variable in the exponent.
4. Words: "increases by $5$ each year" is linear. "Increases by $5\%$ each year" is exponential.

### Reading a table

Table: $t=0,1,2,3$ gives $y=3,6,12,24$.
1. Differences: $3,6,12$. Not constant.
2. Ratios: $6/3=2$, $12/6=2$, $24/12=2$. Constant.
3. So it is exponential, $y=3\cdot2^t$.

Answer: exponential with factor $2$.

### Growth factor models

An exponential model is $y=a\cdot b^t$. Here $a$ is the starting value (at $t=0$), $b$ is the **growth factor** per step, and $t$ is the number of steps.

If the rate is $r$ per step (as a decimal):
1. Growth: $b=1+r$, so $y=a(1+r)^t$. Then $b>1$.
2. Decay: $b=1-r$, so $y=a(1-r)^t$. Then $0<b<1$.

On the TI-30XS, type the base, press the $\wedge$ key, then the exponent. Example: $1.05\wedge10$.

### Population growth

A town of $20{,}000$ people grows $3\%$ per year. Find the population after $8$ years.
1. $a=20000$, $b=1+0.03=1.03$.
2. $y=20000(1.03)^8$.
3. Keys: $1.03\wedge8$ gives $1.26677$; times $20000$ gives $25335.4$.

Answer: about $25{,}335$ people.

### Value decay

A car worth $\$18{,}000$ loses $12\%$ of its value each year. What is it worth after $4$ years?
1. $b=1-0.12=0.88$.
2. $y=18000(0.88)^4$.
3. $0.88^4=0.59969$; times $18000$ is about $10795$.

Answer: about $\$10{,}795$.

### Continuous growth, decay, and logarithms

Some models use the number $e\approx2.71828$ (the $e^x$ key on the TI-30XS, 2nd then ln).

1. Continuous compounding: $A=Pe^{rt}$, with $P$ the starting amount, $r$ the yearly rate as a decimal, $t$ in years.
2. Decay: $N(t)=N_0e^{-kt}$, with $k>0$.

The **natural logarithm** $\ln$ undoes $e^x$. To solve for a time $t$:
1. Isolate the $e$ term.
2. Take $\ln$ of both sides.
3. Divide.

Doubling time: set $2P=Pe^{rt}$, so $2=e^{rt}$ and $t=\dfrac{\ln2}{r}$. Half-life: $\tfrac12=e^{-kt}$, so $t=\dfrac{\ln2}{k}$. Note $\ln2\approx0.6931$.

### Continuous interest and doubling time

$\$2{,}000$ is invested at $6\%$ compounded continuously.
1. After $5$ years: $A=2000e^{0.06\cdot5}=2000e^{0.3}$. Since $e^{0.3}=1.34986$, $A\approx\$2699.72$.
2. Doubling time: $t=\ln2/0.06=0.6931/0.06\approx11.55$ years.

Answer: about $\$2{,}699.72$; doubles in about $11.55$ years.

### Half-life

A substance decays by $N=80e^{-0.05t}$ with $t$ in days. When is $20$ left?
1. $20=80e^{-0.05t}$, so $0.25=e^{-0.05t}$.
2. $\ln0.25=-0.05t$. $\ln0.25=-1.3863$.
3. $t=1.3863/0.05=27.73$.

Answer: about $27.7$ days (two half-lives of $13.86$ days).

### Which becomes larger?

To compare a linear and an exponential model:
1. Evaluate both at chosen times, in a table.
2. Look for where they are equal (the lines cross on a graph, or the table values match or swap order).
3. Check later times.

An exponential with $b>1$ always eventually passes any linear model, even if it starts lower, because multiplying a growing amount adds more and more each step.

### Crossover

Plan A: $y=100+50t$. Plan B: $y=10\cdot2^t$.
1. $t=0$: A $=100$, B $=10$.
2. $t=4$: A $=300$, B $=160$.
3. $t=6$: A $=400$, B $=640$.
4. $t=5$: A $=350$, B $=320$.

A is larger through $t=5$, B is larger from $t=6$ and stays larger.

Answer: B passes A between $t=5$ and $t=6$.

### Two savings offers

A friend saves $\$100$ more each month, starting with $\$500$. You start with $\$300$ and your balance grows $10\%$ each month. After $3$ months: friend $\$800$, you $300(1.1)^3\approx\$399.30$. After $24$ months: friend $\$2{,}900$, you $300(1.1)^{24}\approx\$2{,}955$. Your balance passes your friend's near month $24$, despite the slow start.

### Linear versus exponential

| Feature | Linear | Exponential |
|---|---|---|
| Each step | Add a constant | Multiply by a constant |
| Table | Constant differences | Constant ratios |
| Graph | Straight line | Curve |
| Formula | $y=mt+b$ | $y=a\cdot b^t$ |
| Growth / decay | Slope positive / negative | $b>1$ / $0<b<1$ |
| Long run | Eventually passed by growth | Growth eventually wins |

### Common mistakes

- Using $b=0.03$ for $3\%$ growth. Growth needs $b=1+0.03=1.03$.
- Using $b=0.12$ for $12\%$ decay. Use $1-0.12=0.88$.
- Multiplying before the exponent: $20000\cdot1.03^8$ is not $(20000\cdot1.03)^8$. Power first.
- Declaring a winner from one time. Check later times too.
- Forgetting the minus sign in $e^{-kt}$ decay, or using ln on a number before isolating the $e$ term.
- Using $r=6$ instead of $0.06$ in $e^{rt}$.

### Remember

Linear means adding the same amount; exponential means multiplying by the same factor, and growth factor is $1\pm r$. Given enough time, exponential growth always passes linear growth, and $\ln$ finds the time.

### Recap

- Constant differences mean linear; constant ratios mean exponential.
- $y=a(1+r)^t$ models growth; $y=a(1-r)^t$ models decay.
- Continuous models: $A=Pe^{rt}$ and $N=N_0e^{-kt}$.
- Doubling time $=\ln2/r$; half-life $=\ln2/k$.
- Compare models with a table or graph; exponential growth eventually wins.

### Check your understanding

1. A table gives $y=5,10,20,40$ for $t=0,1,2,3$. Which describes it?

   **A. Exponential, multiplying by $2$ each step** (correct)
   B. Linear, adding $5$ each step
   C. Linear, adding $10$ each step
   D. Exponential, adding $2$ each step

   *Why:* Ratios are all $2$, so each step multiplies by $2$. The differences $5,10,20$ change, so it is not linear.

2. A $\$5{,}000$ account grows $4\%$ per year. What is its value after $6$ years, to the nearest dollar?

   **A. $\$6{,}327$** (correct)
   B. $\$6{,}200$
   C. $\$5{,}000$
   D. $\$30{,}000$

   *Why:* $5000(1.04)^6=6326.6$, about $\$6{,}327$. Option $\$6{,}200$ adds $4\%$ of $5000$ six times, which is linear.

3. A machine worth $\$9{,}000$ loses $20\%$ of its value each year. What is it worth after $3$ years?

   **A. $\$4{,}608$** (correct)
   B. $\$3{,}600$
   C. $\$5{,}400$
   D. $\$15{,}552$

   *Why:* $9000(0.8)^3=9000(0.512)=4608$. Using $0.2$ as the factor gives $72$, not sensible.

4. Money grows with continuous compounding at $5\%$ per year. About how many years to double? (Use $\ln2\approx0.693$.)

   **A. $13.9$ years** (correct)
   B. $20$ years
   C. $0.035$ years
   D. $14.4$ years

   *Why:* $t=\ln2/0.05=0.693/0.05=13.86$. Using $100/5=20$ is wrong, and $0.035$ multiplies instead of dividing.

5. A sample decays by $N=100e^{-0.1t}$. At what $t$ is $N=50$, to the nearest tenth?

   **A. $6.9$** (correct)
   B. $5.0$
   C. $10.0$
   D. $0.7$

   *Why:* $0.5=e^{-0.1t}$, so $t=\ln2/0.1=6.93$. Answer $5$ comes from dividing $50$ by $10$ without logs.

6. A: $y=200+40t$. B: $y=5\cdot2^t$. At which time is B first larger than A?

   **A. $t=7$** (correct)
   B. $t=5$
   C. $t=6$
   D. $t=10$

   *Why:* At $t=6$: A $=440$ and B $=5\cdot2^6=320$, so A still leads. At $t=7$: A $=480$ and B $=640$, so B is first larger at $t=7$.

---

## 2.1 🔢 Counting Outcomes with the Multiplication Rule

*You will be able to count the ways a sequence of choices can happen by multiplying options at each step, including problems with repeats and restrictions.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 7.1 The Multiplication Rule for Counting, https://openstax.org/books/contemporary-mathematics/pages/7-1-the-multiplication-rule-for-counting  

**Terms**

- **Multiplication rule**: If one choice can be made in $a$ ways and the next in $b$ ways, the two together can be made in $a \times b$ ways.
- **Outcome**: One complete result of all the choices, such as one full outfit.
- **Step**: One separate choice in a sequence, such as picking a shirt.
- **Repetition allowed**: The same option may be used again in a later step, so the number of options stays the same.
- **Restriction**: A rule that limits the options at a step, such as a first digit that cannot be zero.

### The multiplication rule

A **step** is one choice in a sequence. An **outcome** is one full result of all the choices. The **multiplication rule** says: multiply the number of options at each step.

1. Split the task into steps.
2. Write the number of options for each step.
3. Multiply them.

If you choose 1 of 3 shirts and then 1 of 4 pants, there are $3 \times 4 = 12$ outfits.

### Repeats and no repeats

If **repetition is allowed**, each step has the same number of options. A 3-letter code from 26 letters has $26 \times 26 \times 26 = 17{,}576$ codes.

If repeats are not allowed, each choice uses up one option. Picking 3 different letters gives $26 \times 25 \times 24 = 15{,}600$.

### Menu choices

A lunch has 5 sandwiches, 3 sides and 4 drinks. How many different lunches are there?

1. Sandwich: 5 options.
2. Side: 3 options.
3. Drink: 4 options.
4. Multiply: $5 \times 3 \times 4 = 60$.

Answer: 60 lunches. On the TI-30XS press 5 × 3 × 4 ENTER.

### Deciding the steps

In a word problem, ask: what choices are being made, and in what order? Write one blank for each choice and fill each blank with its number of options.

A **restriction** limits a step. Handle the restricted step first, then fill the other steps. Afterwards check if the answer is reasonable: it should be at least as big as each single count and not larger than all possible unrestricted cases.

### A restriction on the first digit

A 4-digit PIN cannot start with 0. Digits may repeat. How many PINs are there?

1. First digit: 1 to 9, so 9 options.
2. Second, third, fourth digits: 10 options each.
3. Multiply: $9 \times 10 \times 10 \times 10 = 9000$.

Check: without the restriction there would be 10,000, and 9000 is a bit less. That makes sense.

Answer: 9000 PINs.

### No repeats

Five runners race. How many ways can gold, silver and bronze go to different runners?

1. Gold: 5 options.
2. Silver: 4 left.
3. Bronze: 3 left.
4. $5 \times 4 \times 3 = 60$.

Answer: 60 ways.

### License plates

A state makes plates with 3 letters then 3 digits, repeats allowed. The count is $26^3 \times 10^3 = 17{,}576 \times 1000 = 17{,}576{,}000$ plates. That is why a state can give plates to millions of cars.

### Repeats versus no repeats

| Situation | Options at each step | Example (3 steps from 10) |
|---|---|---|
| Repeats allowed | Same every step | $10 \times 10 \times 10 = 1000$ |
| No repeats | Goes down by 1 | $10 \times 9 \times 8 = 720$ |
| First step restricted | Do restricted step first | $9 \times 10 \times 10 = 900$ |

### Common mistakes

- **Adding instead of multiplying.** 3 shirts and 4 pants is 12 outfits, not 7. Each shirt pairs with every pair of pants.
- **Forgetting to reduce options when repeats are not allowed.** Each pick uses up one option.
- **Ignoring a restriction.** A number that cannot start with 0 has 9 first-digit options, not 10.
- **Skipping a step.** List every choice before multiplying.

### Remember

Break the task into steps, count the options for each step, and multiply. Check repeats and restrictions at each step.

### Recap

- Multiply the number of options at each step.
- With repeats allowed, the options stay the same.
- With no repeats, the options drop by one each step.
- Handle restricted steps first.
- Check that the answer is reasonable.

### Check your understanding

1. A café offers 6 coffees, 4 pastries and 2 sizes. How many different orders of one coffee, one pastry and one size are possible?

   **A. $48$** (correct)
   B. $12$
   C. $24$
   D. $8$

   *Why:* Multiply the options: $6 \times 4 \times 2 = 48$. Adding gives 12, which wrongly treats the choices as alternatives instead of combined choices.

2. How many ways can a president, a vice president and a treasurer be chosen from 8 people if nobody holds two jobs?

   A. $512$
   B. $24$
   **C. $336$** (correct)
   D. $56$

   *Why:* Options drop each step: $8 \times 7 \times 6 = 336$. Choosing $8^3 = 512$ allows one person to hold several jobs.

3. A 3-digit house number cannot start with 0, and digits may repeat. How many are possible?

   A. $1000$
   B. $720$
   C. $810$
   **D. $900$** (correct)

   *Why:* First digit has 9 options, the others 10 each: $9 \times 10 \times 10 = 900$. Using 1000 ignores the restriction.

4. A password has 2 letters (26 choices each, repeats allowed) followed by 1 digit (10 choices). How many passwords are there?

   **A. $6760$** (correct)
   B. $520$
   C. $62$
   D. $7000$

   *Why:* $26 \times 26 \times 10 = 6760$. Using $26 \times 25 \times 10 = 6500$ would be wrong because repeats are allowed.

---

## 2.2 🎲 Permutations and Combinations: Order or Not?

*Decide whether order matters in a counting problem, then use factorials, permutations or combinations, including the nPr and nCr keys, to find the number of outcomes.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 7.2 Permutations, https://openstax.org/books/contemporary-mathematics/pages/7-2-permutations; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 7.3 Combinations, https://openstax.org/books/contemporary-mathematics/pages/7-3-combinations  
Hand corrections: 4 (P(5,2) x 4 = 80; 120 and 90 matched no real mistake; misconceptions matched to their options; matches the corrected options)

**Terms**

- **Factorial**: The product of a whole number n and every positive whole number below it, written $n!$, with $0!=1$.
- **Permutation**: An arrangement of items in which the order matters, counted by $P(n,r)=\frac{n!}{(n-r)!}$.
- **Combination**: A selection of items in which the order does not matter, counted by $C(n,r)=\frac{n!}{r!(n-r)!}$.
- **Binomial coefficient**: Another name for $C(n,r)$, read "n choose r", which appears as an entry in Pascal's triangle.
- **Swap test**: A check where you swap two chosen items; if the outcome changes, order matters, and if not, it does not.

### Factorials and permutations

A **factorial** multiplies a whole number by every smaller positive whole number down to 1. We write it $n!$.

$$5! = 5\cdot4\cdot3\cdot2\cdot1 = 120$$

By definition, $0! = 1$.

A **permutation** is an arrangement where order matters, such as a first, second and third place. The number of ways to arrange $r$ items chosen from $n$ different items is:

$$P(n,r)=\frac{n!}{(n-r)!}$$

Steps:
1. Find $n$ (items available) and $r$ (spots to fill).
2. Compute $n!$ and $(n-r)!$.
3. Divide.

Shortcut: $P(n,r)$ is $r$ numbers multiplied, starting at $n$ and counting down. For example $P(7,3)=7\cdot6\cdot5$. Arranging all $n$ items gives $P(n,n)=n!$.

### Race finishes

Eight runners race. How many ways can gold, silver and bronze go to three different runners?

1. Order matters (gold is not silver), so use $P(8,3)$.
2. $P(8,3)=\frac{8!}{5!}=8\cdot7\cdot6$.
3. $8\cdot7=56$, and $56\cdot6=336$.

Answer: 336 ways.

On the TI-30XS: press 8, then **prb**, choose **nPr**, press 3, then **enter**. The display shows 336.

### Combinations and binomial coefficients

A **combination** is a selection where order does not matter, like picking a team. Each group of $r$ items can be arranged in $r!$ ways, and a combination counts that group only once. So we divide those repeats out:

$$C(n,r)=\frac{n!}{r!\,(n-r)!}$$

Steps:
1. Find $n$ and $r$.
2. Compute $P(n,r)$.
3. Divide by $r!$.

The number $C(n,r)$ is also called the **binomial coefficient** "n choose r". These are the numbers in Pascal's triangle: row $n$, position $r$ (counting from 0). For instance, row 4 is 1, 4, 6, 4, 1, so $C(4,2)=6$. Also $C(n,r)=C(n,n-r)$, and $C(n,0)=C(n,n)=1$.

### Choosing a committee

A club has 10 members. How many different 4-person committees can be chosen?

1. Committee members have no ranks, so order does not matter. Use $C(10,4)$.
2. $C(10,4)=\frac{10\cdot9\cdot8\cdot7}{4!}=\frac{5040}{24}$.
3. $5040\div24=210$.

Answer: 210 committees.

On the TI-30XS: press 10, then **prb**, choose **nCr**, press 4, then **enter**. The display shows 210.

### Deciding: does order matter?

Most exam errors come from choosing the wrong method. Use the **swap test**: imagine two chosen items trade places. Does the result become a different outcome?

1. If yes, order matters: use permutations $P(n,r)$.
2. If no, order does not matter: use combinations $C(n,r)$.

Clue words for order: president and vice president, first/second/third, arrangement, line up, password, code, schedule. Clue words for no order: committee, team, group, hand of cards, choose, select, pick a sample.

Some problems have two parts. Treat each part on its own and multiply the counts.

### Two-part problem

From 6 men and 5 women, a group of 2 men and 3 women is chosen. How many groups are possible?

1. A group has no order, so use combinations for each part.
2. Men: $C(6,2)=\frac{6\cdot5}{2}=15$.
3. Women: $C(5,3)=\frac{5\cdot4\cdot3}{6}=10$.
4. Both choices happen together, so multiply: $15\cdot10=150$.

Answer: 150 groups.

### Lottery versus locker

A lottery asks you to pick 5 numbers from 40, and the order you pick them in does not matter. That is $C(40,5)=658{,}008$ possible tickets. A locker code with 3 different digits from 0 to 9 does depend on order, so there are $P(10,3)=10\cdot9\cdot8=720$ codes. The same kind of choosing gives very different counts depending on whether order matters.

### Permutations versus combinations

| | Permutation | Combination |
|---|---|---|
| Order matters? | Yes | No |
| Formula | $\frac{n!}{(n-r)!}$ | $\frac{n!}{r!(n-r)!}$ |
| Calculator key | nPr | nCr |
| Example | Gold, silver, bronze | Committee of 3 |
| Relationship | $P(n,r)=r!\cdot C(n,r)$ | $C(n,r)=\frac{P(n,r)}{r!}$ |
| Size | Larger or equal | Smaller or equal |

### Common mistakes

- **Using the wrong method.** Picking a committee with nPr gives too many. Run the swap test before computing.
- **Forgetting $0!=1$.** Writing $0!=0$ breaks $C(n,n)=1$. Remember that $0!=1$.
- **Computing $(n-r)!$ as $n!-r!$.** Subtract first, then take the factorial: $(8-3)!=5!$.
- **Expanding full factorials by hand.** Cancel instead: $\frac{8!}{5!}=8\cdot7\cdot6$.
- **Adding instead of multiplying for two-part choices.** When both choices happen together, multiply.
- **Entering $n$ and $r$ in the wrong order on the calculator.** Type $n$ first, then the key, then $r$.

### Remember

Ask first: if two chosen items swap places, is it a different outcome? If yes use $P(n,r)$, and if no use $C(n,r)$. Combinations are permutations divided by $r!$ because they ignore ordering.

### Recap

- $n!$ multiplies $n$ down to 1, and $0!=1$.
- $P(n,r)=\frac{n!}{(n-r)!}$ counts ordered arrangements.
- $C(n,r)=\frac{n!}{r!(n-r)!}$ counts unordered selections and equals the binomial coefficient in Pascal's triangle.
- Use the swap test to choose between them.
- Multiply counts for separate parts of one problem.
- On the TI-30XS, use **prb** for nPr and nCr.

### Check your understanding

1. Five friends compete, and a first-place and a second-place prize go to two different people. How many outcomes are possible?

   **A. 20** (correct)
   B. 10
   C. 25
   D. 120

   *Why:* Order matters, so $P(5,2)=5\cdot4=20$. The answer 10 is $C(5,2)$, which ignores who gets first and who gets second.

2. How many different 3-card hands can be dealt from 7 different cards, if the order of the cards does not matter?

   A. 210
   **B. 35** (correct)
   C. 21
   D. 343

   *Why:* $C(7,3)=\frac{7\cdot6\cdot5}{3!}=\frac{210}{6}=35$. The answer 210 is $P(7,3)$, which forgets to divide by $3!$.

3. Which situation should be counted with a combination?

   A. Choosing a president, treasurer and secretary from 9 people
   **B. Choosing 3 of 9 people to serve on a committee** (correct)
   C. Arranging 3 of 9 books on a shelf in a row
   D. Making a 3-digit code from 9 different digits

   *Why:* Committee members hold no special roles, so swapping two gives the same committee. The three officer jobs, shelf positions and code digits all change when swapped.

4. A class of 12 students elects a 4-person committee with no roles. How many committees are possible?

   A. 48
   B. 11,880
   **C. 495** (correct)
   D. 20,736

   *Why:* Order does not matter, so $C(12,4)=\frac{12\cdot11\cdot10\cdot9}{24}=495$. The answer 11,880 is $P(12,4)$, which counts each committee 24 times.

5. What is the value of $\frac{6!}{4!}$?

   A. 2
   B. 1.5
   C. 720
   **D. 30** (correct)

   *Why:* $\frac{6!}{4!}=6\cdot5=30$, since the $4\cdot3\cdot2\cdot1$ part cancels. Answer 2 subtracts the numbers as if $\frac{6!}{4!}=(6-4)!$ were true.

6. A menu has 5 salads and 4 soups. How many ways can you choose 2 different salads and 1 soup, with no order among the dishes?

   A. 14
   **B. 40** (correct)
   C. 20
   D. 80

   *Why:* Salads: $C(5,2)=10$. Soups: $C(4,1)=4$. Multiply: $10\cdot4=40$. The answer 80 uses order for the salads, which does not matter here.

---

## 2.3 🎲 Probability and the Complement Rule

*Find the probability of an event by counting outcomes, and use the complement rule for "at least one" problems.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 7.5 Basic Concepts of Probability, https://openstax.org/books/contemporary-mathematics/pages/7-5-basic-concepts-of-probability; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 7.6 Probability with Permutations and Combinations, https://openstax.org/books/contemporary-mathematics/pages/7-6-probability-with-permutations-and-combinations  
Hand corrections: 5 (garbled key steps; drafting remark left in; 6/45 equals the key 2/15; the model had padded 6/45 by 1/100 to pass; ...)

**Terms**

- **Probability**: A number from 0 to 1 that tells how likely an event is, found as favorable outcomes divided by total equally likely outcomes.
- **Sample space**: The list of all possible outcomes of an activity.
- **Event**: A set of outcomes we are interested in.
- **Combination**: A selection of items where order does not matter, counted by $C(n,r)$.
- **Complement**: The event that A does not happen.
- **At least one**: One or more; its complement is none.

### Basic probability

An **event** is the result we want. The **sample space** is the list of all possible outcomes. If every outcome is equally likely:

$$P(A)=\frac{\text{favorable outcomes}}{\text{total outcomes}}$$

Steps: 1. List or count all outcomes. 2. Count the ones that match the event. 3. Divide. You can write the answer as a fraction, decimal or percent. A probability is always between $0$ (impossible) and $1$ (certain).

### Rolling a die

A fair six-sided die is rolled. Find the probability of an even number.

1. Sample space: $1,2,3,4,5,6$, so 6 outcomes.
2. Favorable: $2,4,6$, so 3 outcomes.
3. $P=\frac{3}{6}=\frac12=0.5=50\%$.

Answer: $\frac12$.

### Probability using counting

When listing takes too long, count with the multiplication rule, permutations (order matters) or combinations (order does not matter). Count the total outcomes, count the favorable outcomes the same way, then divide.

For choosing a group, use $C(n,r)=\frac{n!}{r!(n-r)!}$. On the TI-30XS, type $n$, press [prb], choose nCr, type $r$, press enter.

### Choosing a committee

A group has 5 women and 3 men. Two people are chosen at random. Find the probability both are women.

1. Total ways to choose 2 of 8: $C(8,2)=28$.
2. Favorable ways to choose 2 of 5 women: $C(5,2)=10$.
3. $P=\frac{10}{28}=\frac{5}{14}$.

Answer: $\frac{5}{14}$.

### Complement rule

The **complement** of event A is "A does not happen." Either A happens or it does not, so the two probabilities add to 1:

$$P(\text{not }A)=1-P(A)$$

Use it when the opposite event is easier to find. Example: if the chance of rain is $0.3$, the chance of no rain is $1-0.3=0.7$.

### At least one problems

"At least one" means one or more. Its complement is "none." So:

$$P(\text{at least one})=1-P(\text{none})$$

Steps: 1. Find the probability of none. 2. Subtract from 1. For coin tosses, the number of outcomes is $2^n$ and only one outcome has no heads.

### At least one head

A fair coin is tossed 3 times. Find P(at least one head).

1. Total outcomes: $2\cdot2\cdot2=8$.
2. None means all tails: TTT, so 1 outcome. $P(\text{none})=\frac18$.
3. $P=1-\frac18=\frac78$.

Answer: $\frac78$.

### Quality check at work

A box has 10 phones and 2 are faulty. You test 2 at random. Chance of at least one faulty? Total pairs: $C(10,2)=45$. None faulty: $C(8,2)=28$ pairs, so $P(\text{none})=\frac{28}{45}$. Then $P(\text{at least one})=1-\frac{28}{45}=\frac{17}{45}\approx 0.38$.

### Key rules

| Idea | Formula | Example |
|---|---|---|
| Basic probability | favorable / total | $\frac36$ for even on a die |
| Complement | $1-P(A)$ | $1-0.3=0.7$ |
| At least one | $1-P(\text{none})$ | $1-\frac18=\frac78$ |
| Order matters | permutation | ranking |
| Order does not matter | combination | committee |

### Common mistakes

- Counting outcomes that are not equally likely, such as treating "two heads" and "one head" as equal. List HH, HT, TH, TT instead.
- Using permutations for a group choice. Use the same counting method for favorable and total outcomes.
- Answering with a probability over 1. Check the answer is between 0 and 1.
- Finding P(none) and forgetting to subtract from 1.
- Thinking the opposite of "at least one" is "all." It is "none."

### Remember

Probability is favorable over total when outcomes are equally likely. For "at least one," find the chance of none and subtract from 1.

### Recap

- $P(A)=\frac{\text{favorable}}{\text{total}}$, between 0 and 1.
- Use multiplication rule, permutations or combinations to count big cases.
- $P(\text{not }A)=1-P(A)$.
- $P(\text{at least one})=1-P(\text{none})$.

### Check your understanding

1. A fair die is rolled. What is the probability of getting a number greater than 4?

   **A. $\frac13$** (correct)
   B. $\frac12$
   C. $\frac16$
   D. $\frac23$

   *Why:* Favorable outcomes are 5 and 6, so 2 out of 6, which is $\frac13$. Using 1 favorable outcome gives $\frac16$, but 5 and 6 both count.

2. A club has 4 men and 6 women. Two people are chosen at random. What is the probability both are men?

   **A. $\frac{2}{15}$** (correct)
   B. $\frac{4}{25}$
   C. $\frac{4}{10}$
   D. $\frac{1}{3}$

   *Why:* Favorable: $C(4,2)=6$. Total: $C(10,2)=45$. $\frac{6}{45}=\frac{2}{15}$. Option 4/10 ignores that two people are chosen.

3. The probability that a bus is late is $0.18$. What is the probability it is not late?

   **A. $0.82$** (correct)
   B. $0.18$
   C. $0.72$
   D. $1.18$

   *Why:* $1-0.18=0.82$. Repeating 0.18 gives the chance of being late, not the opposite.

4. A fair coin is tossed 4 times. What is the probability of at least one head?

   **A. $\frac{15}{16}$** (correct)
   B. $\frac{1}{16}$
   C. $\frac{7}{8}$
   D. $\frac{1}{2}$

   *Why:* None means all tails, probability $\frac1{16}$. So $1-\frac1{16}=\frac{15}{16}$. Option $\frac1{16}$ is only the chance of none.

---

## 2.4 🎲 Probability of A and B, A or B

*Find P(A and B) from tables and counts, use the addition rule for P(A or B), and spot mutually exclusive events.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 7.8 The Addition Rule for Probability, https://openstax.org/books/contemporary-mathematics/pages/7-8-the-addition-rule-for-probability  
Hand corrections: 1 (stray '...')

**Terms**

- **Joint probability**: The probability that both event A and event B happen, written P(A and B).
- **Intersection**: The outcomes that are in both A and B at the same time.
- **Union**: The outcomes that are in A, in B, or in both; this is the meaning of A or B.
- **Addition rule**: The formula P(A or B) = P(A) + P(B) - P(A and B).
- **Mutually exclusive events**: Events that cannot both happen at the same time, so they share no outcomes.

### P(A and B) from a table or count

A probability is the number of outcomes you want divided by the total number of outcomes. **A and B** means both events happen together. In a table, it is the one cell where the row for A meets the column for B.

1. Find the cell (or overlap in a diagram) that has both A and B.
2. Divide that count by the total of everyone or everything.

You read P(A) and P(B) from the same data. P(A) uses the whole row or column total for A, divided by the grand total.

### Reading a table

A club has 50 members. Of them, 30 are women, 20 are men. 18 women and 8 men play chess.

Find P(woman and chess): the cell is 18, so $\frac{18}{50}=0.36$.

Find P(woman): $\frac{30}{50}=0.6$.

Find P(chess): chess players total $18+8=26$, so $\frac{26}{50}=0.52$.

### The addition rule

**A or B** means A happens, B happens, or both. If you add P(A) and P(B), the outcomes in both are counted twice. So subtract them once:

$$P(A \text{ or } B)=P(A)+P(B)-P(A \text{ and } B)$$

Steps:
1. Find P(A).
2. Find P(B).
3. Find P(A and B).
4. Add the first two, then subtract the third.

### Using the addition rule

Use the club above. Find P(woman or chess).

1. $P(\text{woman})=0.6$
2. $P(\text{chess})=0.52$
3. $P(\text{woman and chess})=0.36$
4. $0.6+0.52-0.36=0.76$

Check by counting: women (30) plus men who play chess (8) is 38, and $\frac{38}{50}=0.76$.

Answer: $0.76$.

### Mutually exclusive events

Two events are **mutually exclusive** if they cannot both happen. They share no outcomes, so $P(A \text{ and } B)=0$. The addition rule then becomes simpler:

$$P(A \text{ or } B)=P(A)+P(B)$$

Example: on one roll of a die, "roll a 2" and "roll a 5" cannot both happen. $P(2 \text{ or } 5)=\frac16+\frac16=\frac13$. But "even" and "greater than 3" can both happen (4 and 6), so they are not mutually exclusive.

### Checking for exclusive events

A card is drawn from a standard 52-card deck. Find P(king or queen).

1. A card cannot be both, so the events are mutually exclusive.
2. $P(\text{king})=\frac4{52}$, $P(\text{queen})=\frac4{52}$.
3. Add: $\frac{8}{52}=\frac{2}{13}$.

Now find P(king or heart). A king of hearts exists, so subtract it: $\frac4{52}+\frac{13}{52}-\frac1{52}=\frac{16}{52}=\frac4{13}$.

### Survey at work

In a company of 200 workers, 120 drive to work, 60 take a bus, and 30 do both on different days. What fraction use a car or a bus? Driving and bus are not exclusive, since 30 do both. $\frac{120}{200}+\frac{60}{200}-\frac{30}{200}=\frac{150}{200}=0.75$. So 75% use a car or a bus.

### And, or, and exclusive

| Idea | Meaning | How to find it |
|---|---|---|
| A and B | Both happen | Overlap cell, divided by total |
| A or B | At least one happens | $P(A)+P(B)-P(A \text{ and } B)$ |
| Mutually exclusive | Cannot both happen | $P(A \text{ and } B)=0$ |
| A or B, exclusive | One or the other | $P(A)+P(B)$ |

### Common mistakes

- **Forgetting to subtract the overlap.** Adding P(A) and P(B) counts shared outcomes twice. Always ask whether both can happen.
- **Using the exclusive rule by default.** Only drop the overlap when the events truly share no outcomes.
- **Dividing by the wrong total.** P(A and B) uses the grand total, not the row total.
- **Thinking "or" means exactly one.** In math, A or B includes both.

### Key idea

A or B means add the two probabilities and subtract the overlap, so nothing is counted twice. If the events cannot both happen, the overlap is 0 and you just add.

### Summary

- P(A and B) is the overlap count divided by the total.
- Read P(A) and P(B) from row and column totals.
- $P(A \text{ or } B)=P(A)+P(B)-P(A \text{ and } B)$.
- Mutually exclusive events cannot both happen, so $P(A \text{ and } B)=0$.
- For exclusive events, $P(A \text{ or } B)=P(A)+P(B)$.

### Check your understanding

1. In a class of 40 students, 25 are in band, 15 are in choir, and 6 are in both. What is P(band and choir)?

   **A. $\frac{6}{40}$** (correct)
   B. $\frac{6}{25}$
   C. $\frac{34}{40}$
   D. $\frac{40}{40}$

   *Why:* Students in both number 6 out of 40 total, so the probability is 6/40. Using 6/25 divides by the band total instead of the grand total.

2. For a group, P(A)=0.5, P(B)=0.4 and P(A and B)=0.2. What is P(A or B)?

   A. $0.9$
   **B. $0.7$** (correct)
   C. $0.1$
   D. $0.2$

   *Why:* 0.5 + 0.4 - 0.2 = 0.7. Choosing 0.9 forgets to subtract the overlap.

3. In a survey of 100 people, 60 own a cat, 30 own a dog, and 10 own both. How many people have a cat or a dog?

   A. 90
   **B. 80** (correct)
   C. 70
   D. 60

   *Why:* 60 + 30 - 10 = 80. The answer 90 counts the 10 pet owners with both animals twice.

4. One card is drawn from a 52-card deck. What is P(king or queen)?

   A. $\frac{1}{26}$
   **B. $\frac{2}{13}$** (correct)
   C. $\frac{16}{2704}$
   D. $\frac{7}{52}$

   *Why:* No card is both a king and a queen, so add: 4/52 + 4/52 = 8/52 = 2/13. Multiplying would be wrong because this is an or question.

5. A die is rolled once. Which pair of events is mutually exclusive?

   A. Roll even; roll greater than 3
   B. Roll odd; roll less than 4
   C. Roll a 6; roll even
   **D. Roll a 2; roll a 5 or 6** (correct)

   *Why:* A roll of 2 cannot also be 5 or 6, so those events share no outcomes. Odd and less than 4 share 1 and 3, so they are not exclusive.

---

## 2.5 🎲 Conditional Probability and Independent Events

*Find the probability of an event given another, test whether events are independent, and tell independent events from mutually exclusive ones.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 7.9 Conditional Probability and the Multiplication Rule, https://openstax.org/books/contemporary-mathematics/pages/7-9-conditional-probability-and-the-multiplication-rule  
Hand corrections: 7 (a bare | splits the table cell; x^2 gives 0.25, not 0.125; three options were all 2/5 (P(band) happened to equal the answer); new numbers so each option is different; ...)

**Terms**

- **Conditional probability**: The probability that A happens given that B has already happened, written $P(A|B)$.
- **Given event**: The event after the word 'given'; it is the new, smaller group you look at.
- **Independent events**: Events where one happening does not change the probability of the other.
- **Multiplication rule**: For independent events, $P(A \text{ and } B) = P(A)\cdot P(B)$.
- **Mutually exclusive events**: Events that cannot both happen at the same time.

### Conditional probability

Conditional probability is the chance of event A when you already know event B happened. We write it $P(A|B)$ and say 'probability of A given B'. The event after the bar is the **given**. It becomes your whole new group.

Formula: $$P(A|B)=\frac{P(A \text{ and } B)}{P(B)}$$

From a two-way table, use these steps:
1. Find the row or column for the given event B.
2. Use only that row or column. Its total is the bottom of your fraction.
3. Count how many in it also have A. That is the top.
4. Divide: top / total of the given group.

### Conditional probability from a table

A group of 100 workers: 60 are women, 40 are men. 30 women and 10 men take the bus. Find P(woman | bus).

1. The given is 'bus'. Bus riders: $30+10=40$.
2. Women among them: 30.
3. $P(\text{woman}|\text{bus})=\frac{30}{40}=0.75$.

Check with the formula: $\frac{30/100}{40/100}=0.75$. Answer: $0.75$. Note that P(bus | woman) $=30/60=0.5$ is different.

### Independent events and the multiplication rule

Two events are independent if knowing one happened does not change the probability of the other. Test it: events A and B are independent if $P(A|B)=P(A)$.

For independent events, multiply:
$$P(A \text{ and } B)=P(A)\cdot P(B)$$
Repeated coin tosses, or dice rolls, are independent. To test with data, check whether $P(A \text{ and } B)$ equals $P(A)\cdot P(B)$.

### Testing and using independence

In the table above, is being a woman independent of riding the bus?

1. $P(\text{woman})=60/100=0.6$.
2. $P(\text{woman}|\text{bus})=0.75$.
3. $0.75\ne0.6$, so they are not independent.

Coin example: the chance of 3 heads in a row is $0.5\times0.5\times0.5=0.125$. On the TI-30XS type $0.5 \wedge 3$ and press enter.

### Independent versus mutually exclusive

Mutually exclusive events cannot both happen, so $P(A \text{ and } B)=0$. Independent events can both happen and do not affect each other.

If A and B are mutually exclusive and both have positive probability, then knowing B happened makes A impossible: $P(A|B)=0\ne P(A)$. So they are never independent. Ask two questions: can both happen together? Does one change the chance of the other?

### Everyday use: a medical test

A clinic records 200 people. 50 are smokers, and 10 of those smokers have a cough problem. The chance a smoker has the problem is $10/50=0.2$. If 20 of all 200 people have it, the overall chance is $0.1$. Since $0.2\ne0.1$, smoking and the problem are not independent in this data.

### Independent vs mutually exclusive

| Idea | Independent | Mutually exclusive |
|---|---|---|
| Meaning | One does not change the other's chance | Cannot both happen |
| $P(A \text{ and } B)$ | $P(A)\cdot P(B)$ | $0$ |
| $P(A\mid B)$ | $P(A)$ | $0$ |
| Example | Two coin tosses | One toss: heads and tails |

### Common mistakes

- Mixing up the given: $P(A|B)$ is not $P(B|A)$. Divide by the total of the event after the bar.
- Dividing by the grand total in a table. Use only the given row or column.
- Thinking mutually exclusive means independent. With positive probabilities they are never independent.
- Multiplying when events are not independent. Check $P(A|B)=P(A)$ first.
- Thinking a coin is 'due' for tails after heads. Tosses are independent.

### Key ideas

$P(A|B)$ means restrict to B, then find the share that is A. Events are independent when $P(A|B)=P(A)$, and then you multiply; mutually exclusive events with positive probability are never independent.

### Summary

- $P(A|B)=P(A \text{ and } B)/P(B)$; B is the given group.
- In a table, use only the given row or column.
- Independent: $P(A|B)=P(A)$, so $P(A \text{ and } B)=P(A)P(B)$.
- Mutually exclusive: $P(A \text{ and } B)=0$.
- Mutually exclusive events with positive probabilities are not independent.

### Check your understanding

1. In a class of 50 students, 20 are in band, and 6 of the band students are also in choir. What is P(choir | band)?

   A. $\frac{6}{50}$
   B. $\frac{20}{50}$
   **C. $\frac{6}{20}$** (correct)
   D. $\frac{14}{20}$

   *Why:* Only the 20 band students count, and 6 of them are in choir, so P(choir | band) = 6/20 = 3/10. Dividing by all 50 students gives 6/50, which is P(band and choir), not the conditional probability.

2. A fair coin is tossed 3 times. What is the probability of getting heads all 3 times?

   A. $\frac{1}{2}$
   B. $\frac{3}{2}$
   C. $\frac{1}{6}$
   **D. $\frac{1}{8}$** (correct)

   *Why:* Tosses are independent, so multiply: $\frac12\cdot\frac12\cdot\frac12=\frac18$. Adding gives a number that is not even a valid probability.

3. $P(A)=0.5$, $P(B)=0.4$ and $P(A \text{ and } B)=0.2$. Which statement is right?

   **A. A and B are independent because $0.5\cdot0.4=0.2$** (correct)
   B. A and B are not independent because $0.5\cdot0.4\ne0.2$
   C. A and B are independent because $0.5+0.4\ne0.2$
   D. A and B are not independent because $P(A \text{ and } B)$ is not zero

   *Why:* Independence needs $P(A)P(B)=P(A \text{ and } B)$. Here $0.5\times0.4=0.2$, so they are independent. A nonzero overlap does not rule out independence.

4. On one roll of a die, A is 'roll a 2' and B is 'roll an odd number'. Which description is correct?

   A. Independent and not mutually exclusive
   B. Neither independent nor mutually exclusive
   C. Mutually exclusive and independent
   **D. Mutually exclusive but not independent** (correct)

   *Why:* A 2 is never odd, so they cannot both happen: mutually exclusive. Since both have positive probability, $P(A|B)=0\ne P(A)=\frac16$, so not independent. Calling them independent confuses the two ideas.

---

## 2.6 🎲 Expected Value: Is the Game Worth It?

*Learn to find the expected value of a game or decision and use it to tell whether it is fair or worth playing.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 7.11 Expected Value, https://openstax.org/books/contemporary-mathematics/pages/7-11-expected-value  

**Terms**

- **Expected value**: The long-run average result, found by multiplying each outcome's value by its probability and adding.
- **Outcome**: One possible result of a game or event, such as winning a prize or losing your bet.
- **Net gain**: What you win minus what you paid to play; it is negative if you lose money.
- **Fair game**: A game whose expected value is 0, so nobody has an edge in the long run.
- **Cost to play**: The price paid to enter a game, which must be compared with the expected winnings.

### What expected value means

An **outcome** is one possible result. Each outcome has a value (money won or lost) and a probability (how likely it is). The **expected value** (EV) is the average result per play if you repeated the game many, many times.

Steps:
1. List every outcome.
2. Write each value as a **net** amount (gain minus cost; losses are negative).
3. Write each probability. They should add to 1.
4. Multiply value by probability for each outcome.
5. Add the products.

$$EV = x_1p_1 + x_2p_2 + \cdots + x_np_n$$

The EV does not have to be a possible result of one play. It is a long-run average.

### A ticket game

You pay $\$2$ to roll a fair die. If you roll a 6, you get $\$9$ back. Otherwise you get nothing. Find the EV of net gain.

1. Roll a 6: net gain $9-2=7$, probability $\frac{1}{6}$.
2. Roll 1 to 5: net gain $-2$, probability $\frac{5}{6}$.
3. Multiply and add:
$$EV = 7\cdot\frac16 + (-2)\cdot\frac56 = \frac{7-10}{6} = -\frac12$$

Answer: $-\$0.50$. On average you lose 50 cents per play.

On the TI-30XS, press: 7 ÷ 6 + ( (-) 2 ) × 5 ÷ 6 ENTER. Use the (-) key for negatives.

### Fair games and decisions

A **fair game** has $EV = 0$. If $EV>0$ the game favors you. If $EV<0$ it favors the house.

You can also compare the expected prize with the **cost to play**:
$$\text{net EV} = \text{expected prize} - \text{cost}$$

For decisions between options, find the EV of each and choose the higher one (when money is the only goal). A fair price for a game is the expected prize.

### Is the raffle worth it?

A raffle sells 500 tickets at $\$5$ each. One prize is $\$1000$. You buy one ticket.

1. Win: net $1000-5=995$, probability $\frac{1}{500}$.
2. Lose: net $-5$, probability $\frac{499}{500}$.
3. $EV = \frac{995 - 5\cdot 499}{500} = \frac{995-2495}{500} = -3$.

Answer: $EV=-\$3$, so it is not fair and favors the organizer. A fair ticket price would be $\frac{1000}{500}=\$2$.

### Insurance

A $\$300$ yearly phone-protection plan covers a $\$600$ repair. Suppose the chance you need the repair is $0.1$. Expected repair cost is $600(0.1)=\$60$. You pay $\$300$ to avoid an expected $\$60$, so on average the plan costs you $\$240$. Insurers earn money this way. Still, people may buy insurance to avoid a rare large loss, even with negative EV.

### Reading the EV

| EV of net gain | Meaning | Decision by money alone |
|---|---|---|
| Positive | Favors you; you win on average | Worth playing |
| Zero | Fair game | No average gain or loss |
| Negative | Favors the house; you lose on average | Not worth playing |

### Common mistakes

- **Forgetting the cost.** A $\$9$ prize on a $\$2$ ticket is a net gain of $\$7$. Always use net values, or subtract the cost at the end.
- **Losses not negative.** A loss must be a negative number.
- **Averaging values without probabilities.** $\frac{7+(-2)}{2}$ is wrong when outcomes are not equally likely.
- **Thinking EV is what happens next play.** It is a long-run average, not a promise for one game.
- **Probabilities that do not add to 1.** Check that you listed every outcome.

### Remember

Expected value is the sum of (net value × probability) over all outcomes. Zero means fair, positive favors you, and negative favors the house.

### Recap

- List outcomes, net values and probabilities.
- Multiply each value by its probability and add.
- EV is a long-run average per play.
- $EV=0$ means a fair game.
- Compare expected prize with cost to decide if it is worth it.
- For choices, pick the option with the higher EV.

### Check your understanding

1. You pay $\$1$ to flip a fair coin. Heads pays you $\$3$ back; tails pays nothing. What is the expected net gain per play?

   **A. $\$0.50$** (correct)
   B. $\$1.50$
   C. $\$2.00$
   D. $-\$0.50$

   *Why:* Heads: net $+2$, tails: net $-1$. $EV=2(0.5)+(-1)(0.5)=0.5$. The $1.50$ is the expected prize before subtracting the cost.

2. A spinner gives $\$10$ with probability $0.2$, $\$4$ with probability $0.3$, and $\$0$ otherwise. What is the expected value of the prize?

   **A. $\$3.20$** (correct)
   B. $\$7.00$
   C. $\$2.00$
   D. $\$14.00$

   *Why:* $10(0.2)+4(0.3)+0(0.5)=2+1.2=3.2$. Adding the prizes and ignoring probabilities gives 14, which is wrong.

3. A game costs $\$4$ to play and the expected prize is $\$3$. What is the expected net value, and who is favored?

   **A. $-\$1$; the house is favored** (correct)
   B. $+\$1$; you are favored
   C. $\$0$; the game is fair
   D. $-\$3$; the house is favored

   *Why:* Net EV is $3-4=-1$, so you lose $\$1$ per play on average and the house is favored. A positive $1$ comes from subtracting in the wrong order.

4. A raffle has 200 tickets and one $\$100$ prize. What ticket price makes the raffle fair?

   **A. $\$0.50$** (correct)
   B. $\$2.00$
   C. $\$100.00$
   D. $\$0.005$

   *Why:* Expected prize is $100\cdot\frac1{200}=0.5$. A fair price equals the expected prize. $\$2$ would be wrong because it favors the organizer.

5. Option A gives $\$50$ for sure. Option B gives $\$120$ with probability $0.4$ and $\$0$ otherwise. Which has the higher expected value, and what is it?

   A. B, with $\$48$
   **B. A, with $\$50$ since it is certain** (correct)
   C. B, with $\$120$
   D. A and B are equal at $\$50$

   *Why:* B: $120(0.4)=48$, which is less than A's $50$. So A has the higher EV. Choosing B because of its large prize ignores the probability.

---

## 3.1 📊 Reading Tables, Bar Graphs and Line Graphs

*You will be able to pick exact values from tables and graphs, compare amounts, and find changes and trends over time.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 8.2 Visualizing Data, https://openstax.org/books/contemporary-mathematics/pages/8-2-visualizing-data  
Hand corrections: 1 (the stated reason did not give 65)

**Terms**

- **Table**: A grid of rows and columns that lists values so you can look them up exactly.
- **Bar graph**: A graph that uses the height or length of bars to show and compare amounts for different categories.
- **Line graph**: A graph that connects points with line segments to show how a value changes over time.
- **Scale**: The numbers along an axis, which tell you how much each step or gridline is worth.
- **Axis label**: The words beside an axis that say what is measured and in which units.
- **Change**: The new reading minus the old reading; it is positive for a rise and negative for a fall.
- **Trend**: The overall direction of values over time: rising, falling or steady.

### Reading tables, bar graphs and line graphs

A **table** lists values in rows and columns. To read it: 1. Read the title and the units. 2. Find the row you want. 3. Find the column you want. 4. Read the value where they meet.

A **bar graph** shows categories, such as months or stores, each with a bar. The **scale** is the set of numbers on the side. Read across from the top of the bar to the scale. If the bar ends between two gridlines, estimate the value halfway between them.

A **line graph** shows a value over time. The time is along the bottom. Find the time, go up to the point, then go across to the scale.

Always check the **axis labels** and units first. A scale might count by 5s, 10s or 1,000s, and the units might be dollars, or thousands of dollars. To compare amounts, read both values and then say which is larger, or find how many times larger it is.

### Example: a table look-up and comparison

Table: Books sold (in hundreds)

| Month | Store A | Store B |
|---|---|---|
| Jan | 12 | 9 |
| Feb | 15 | 14 |
| Mar | 11 | 16 |

How many more books did Store B sell than Store A in March?

1. Row March, column Store B: 16 hundred.
2. Row March, column Store A: 11 hundred.
3. Subtract: $16-11=5$ hundred.

Answer: 500 books. The units are hundreds, so $5$ means $500$.

### Changes and trends over time

A **change** is the new value minus the old value. $$\text{change}=\text{new}-\text{old}$$ A positive answer means a rise. A negative answer means a fall. Zero means no change.

A **trend** is the overall direction. If the line goes up as time passes, the trend is rising. If it goes down, it is falling. If it stays level, it is steady. A line that goes up and down may have a rising trend overall.

For multi-step questions: 1. Read each value you need. 2. Write down what each one means. 3. Do the subtraction, addition or comparison the question asks for. 4. Give the answer with its units.

### Example: change from a line graph

A line graph of a town's population (in thousands) shows these points: 2010: 40, 2015: 46, 2020: 43.

1. Change 2010 to 2015: $46-40=6$, a rise of 6 thousand.
2. Change 2015 to 2020: $43-46=-3$, a fall of 3 thousand.
3. Overall 2010 to 2020: $43-40=3$, so a rise of 3 thousand.

Answer: the population rose 6,000, then fell 3,000. Overall it rose by 3,000. A calculator is not needed, but to check, press 43 − 40 ENTER on the TI-30XS.

### Real life: checking a phone bill

A bar graph shows your monthly data use in GB: Jan 4, Feb 6, Mar 9, Apr 8. Your plan allows 7 GB. In which months did you go over? Read each bar and compare with 7: March (9) and April (8). In March you went over by $9-7=2$ GB.

### Which display for which job

| Display | Best for | How to read a value |
|---|---|---|
| Table | Exact values | Row meets column |
| Bar graph | Comparing categories | Top of bar across to scale |
| Line graph | Change over time | Point up from time, across to scale |
| Change | New minus old | Positive = rise, negative = fall |

### Common mistakes

- **Ignoring units.** A value of 5 in thousands is 5,000. Always read the labels.
- **Misreading the scale.** If gridlines count by 10s, one step is not 1. Check what each gridline is worth.
- **Subtracting in the wrong order.** Change is new minus old. Reversing it flips a rise into a fall.
- **Reading the wrong row or column.** Run a finger along the row and column until they meet.
- **Judging the trend from two points only.** Look at the whole line before saying rising or falling.

### Remember

Read the title, labels, units and scale before reading any value. Change equals new minus old, and the trend is the overall direction of the line.

### Summary

- Tables give exact values where a row and column meet.
- Bar graphs compare categories by bar height against the scale.
- Line graphs show change over time.
- Check units and the scale step first.
- Change = new − old; positive is a rise, negative is a fall.
- For multi-step questions, read each value, then calculate, and include units.

### Check your understanding

1. A table shows Store A sold 11 hundred books and Store B sold 16 hundred in March. How many more books did Store B sell?

   **A. 500** (correct)
   B. 5
   C. 2,700
   D. 1,600

   *Why:* $16-11=5$ hundred, which is 500 books. Answering 5 forgets that the units are hundreds.

2. On a bar graph, the scale counts by 20s. A bar ends halfway between the 60 and 80 gridlines. What is its value?

   **A. 70** (correct)
   B. 65
   C. 75
   D. 60

   *Why:* Halfway between 60 and 80 is 70. Choosing 65 reads the halfway point between 60 and 70, as if the gridlines were 10 apart; they are 20 apart.

3. A line graph shows 40 thousand people in 2010 and 46 thousand in 2015, then 43 thousand in 2020. What is the change from 2015 to 2020, in thousands?

   **A. $-3$** (correct)
   B. $3$
   C. $6$
   D. $-6$

   *Why:* New minus old: $43-46=-3$, a fall of 3 thousand. Answering 3 loses the direction of the change.

4. Monthly data use in GB was Jan 4, Feb 6, Mar 9, Apr 8. The plan allows 7 GB. How many GB over the limit in total across the months that went over?

   **A. 3** (correct)
   B. 2
   C. 1
   D. 27

   *Why:* March is over by $9-7=2$ and April by $8-7=1$. The total is 3 GB. Answering 2 counts only March.

---

## 3.2 🥧 Reading Circle Graphs and Finding Amounts

*You will be able to read the percent shown by each part of a circle graph, find a missing share, and turn percents into amounts or amounts into totals.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 8.2 Visualizing Data, https://openstax.org/books/contemporary-mathematics/pages/8-2-visualizing-data  

**Terms**

- **circle graph**: A circle cut into slices that shows how a whole is split into parts, also called a pie chart.
- **sector**: One slice of a circle graph, which stands for one part of the whole.
- **missing share**: The percent of a slice not labeled, found by subtracting the other percents from 100%.
- **total (whole)**: The amount that the whole circle stands for, which is 100% of the data.
- **part amount**: The actual number a sector stands for, found by multiplying the total by the sector's percent.

### Reading a circle graph

A **circle graph** (pie chart) shows a whole split into parts. Each slice is called a **sector**. A bigger slice means a bigger share.

The whole circle is $100\%$, so all the sector percents add up to $100\%$.

To read a graph:
1. Find the sector and read its percent label.
2. To compare two sectors, look at which percent is larger, or subtract them to find how many points apart they are.
3. To find a **missing share**, add the known percents and subtract the sum from $100\%$.

### Finding a missing share

A graph shows how a family spends its money: rent $35\%$, food $20\%$, transport $15\%$, savings $10\%$, and other (no label).

1. Add the known shares: $35+20+15+10=80$.
2. Subtract from 100: $100-80=20$.

Answer: Other is $20\%$. Rent is $35-20=15$ percentage points larger than food.

### Turning percents into amounts

A circle graph often comes with a **total**. Then a sector's percent tells you its real amount.

**Part from the whole:**
1. Change the percent to a decimal (move the point two places left): $35\%=0.35$.
2. Multiply: part $=$ total $\times$ decimal.

**Whole from a part:**
1. Change the percent to a decimal.
2. Divide: total $=$ part $\div$ decimal.

For comparisons, find each amount first, then subtract or compare. Or subtract the percents first, then take that percent of the total. Both ways give the same answer.

### Part from the total

A school has 1,200 students. A circle graph shows $45\%$ ride the bus. How many ride the bus?

1. $45\%=0.45$.
2. $1200\times0.45=540$.

On the TI-30XS press: 1200 × 0.45 enter.

Answer: 540 students.

### Whole from a part, then a comparison

In a survey graph, $18\%$ chose tea, and 90 people chose tea. Coffee was $42\%$. How many more chose coffee than tea?

1. Find the total: $90\div0.18=500$.
2. Coffee: $500\times0.42=210$.
3. Difference: $210-90=120$.

Check: $42-18=24$ points, and $0.24\times500=120$.

Answer: 120 more people chose coffee.

### A monthly budget

Maria earns $\$2{,}500$ a month. Her budget graph shows $30\%$ for rent, $12\%$ for food, and $8\%$ for a car. The rest is savings. Savings is $100-30-12-8=50\%$. That is $2500\times0.50=\$1{,}250$. Rent alone is $2500\times0.30=\$750$.

### Which step to use

| You know | You want | Do this |
|---|---|---|
| All but one percent | Missing percent | $100\%-$ sum of others |
| Total and percent | Part amount | total $\times$ decimal |
| Part amount and percent | Total | part $\div$ decimal |
| Two percents and total | How much more | (percent difference) $\times$ total |

### Common mistakes

- **Forgetting to convert the percent.** Using $35$ instead of $0.35$ gives a huge answer. Move the point two places left first.
- **Multiplying when you should divide.** If the amount is a part and you want the total, divide. Check that the total is bigger than the part.
- **Percents not adding to 100.** If your missing share is negative or the sum is off, re-add.
- **Mixing up points and percent.** $42\%$ minus $18\%$ is $24$ percentage points, which is $24\%$ of the total, not of the smaller part.

### Remember

The whole circle is $100\%$, so a missing share is $100\%$ minus the rest. Multiply the total by the decimal to get a part, and divide a part by the decimal to get the total.

### Recap

- A circle graph splits a whole into sectors that add to $100\%$.
- Missing share $=100\%-$ the known shares.
- Part $=$ total $\times$ percent as a decimal.
- Total $=$ part $\div$ percent as a decimal.
- For comparisons, find the amounts and subtract, or subtract percents and use the total.

### Check your understanding

1. A circle graph shows $40\%$ red, $25\%$ blue, $15\%$ green, and the rest yellow. What percent is yellow?

   **A. $20\%$** (correct)
   B. $80\%$
   C. $25\%$
   D. $10\%$

   *Why:* Add 40+25+15=80, then 100-80=20. Choosing 80% stops after adding and forgets to subtract from 100.

2. A town has 8,000 voters. A circle graph shows $35\%$ voted for Option A. How many voted for Option A?

   **A. 2,800** (correct)
   B. 280
   C. 2,285
   D. 8,035

   *Why:* $8000\times0.35=2800$. Using 0.035 or forgetting to convert the percent gives wrong sizes.

3. On a circle graph, $12\%$ of a company's workers drive trucks, and that is 30 workers. How many workers does the company have?

   **A. 250** (correct)
   B. 3.6
   C. 360
   D. 42

   *Why:* Divide the part by the decimal: $30\div0.12=250$. Multiplying gives 3.6, which is smaller than the part and cannot be the total.

4. A graph of 600 shoppers shows $38\%$ bought shoes and $23\%$ bought hats. How many more bought shoes than hats?

   **A. 90** (correct)
   B. 15
   C. 228
   D. 138

   *Why:* The difference is $38-23=15$ points, and $0.15\times600=90$. Choosing 15 leaves the answer as a percent instead of a number of shoppers.

---

## 3.3 📊 Histograms and Scatterplots

*Read histograms and scatterplots to count values, describe shape and relationships, and pick the best graph for a data set.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 8.2 Visualizing Data, https://openstax.org/books/contemporary-mathematics/pages/8-2-visualizing-data; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 8.8 Scatter Plots, Correlation, and Regression Lines, https://openstax.org/books/contemporary-mathematics/pages/8-8-scatter-plots-correlation-and-regression-lines  

**Terms**

- **histogram**: A graph with touching bars that shows how many values fall in each range of numbers.
- **interval**: A range of values, such as 10 to 19, that one histogram bar covers.
- **skewed**: A shape with a long tail on one side, so the data stretch out in that direction.
- **scatterplot**: A graph that shows each pair of values as one point.
- **positive association**: A pattern where points rise from left to right, so both quantities increase together.
- **negative association**: A pattern where points fall from left to right, so one quantity goes up as the other goes down.
- **distribution**: The way data values are spread out across their possible range.

### Reading a histogram

A **histogram** shows how many values fall in each range. Each range is an **interval**, and the height of its bar is the count. The bars touch because the intervals run one right after another.

1. Find the interval on the bottom axis.
2. Read the bar height on the side axis. That is how many values are in that interval.
3. To find a total, add the heights of the bars you need.

To describe the shape, look at the peaks. **Symmetric** means the left and right sides look like mirror images. **Skewed right** means a long tail toward the high numbers. **Skewed left** means a long tail toward the low numbers. A graph with two high bars separated by a dip has two peaks.

### Counting from a histogram

A histogram of quiz scores has these bar heights: 0-9: 2, 10-19: 5, 20-29: 9, 30-39: 4. How many scores are 20 or more, and how many scores are there in all?

1. Scores of 20 or more are in the bars 20-29 and 30-39.
2. Add: $9+4=13$.
3. For the total, add all bars: $2+5+9+4=20$.

Answer: 13 scores are 20 or more, and there are 20 scores in all. The tallest bar is 20-29, so most scores are there.

### Reading a scatterplot

A **scatterplot** shows pairs of values. Each point has an $x$ value (across) and a $y$ value (up). A point at $(3, 70)$ means $x=3$ and $y=70$.

1. Read a point by going across to its $x$ value, then up to its $y$ value.
2. Look at the overall direction of the points from left to right.
3. Points that rise show a **positive association**. Points that fall show a **negative association**. Points with no direction show no clear pattern.

The closer the points sit to a line, the stronger the pattern. Be careful: two things moving together does not prove one causes the other. A third factor may affect both.

### Describing a scatterplot

A scatterplot shows hours of study ($x$) and test score ($y$). The points are $(1,55)$, $(2,60)$, $(3,68)$, $(4,75)$, $(5,82)$.

1. As $x$ goes from 1 to 5, $y$ goes from 55 to 82.
2. The $y$ values always rise as $x$ rises.
3. So the association is positive.

Answer: more study hours go with higher scores. This shows association, not proof that studying alone causes the scores.

### Choosing the best graph

Match the graph to the question you want to answer.

1. **Bar graph**: compare amounts across categories.
2. **Line graph**: show change over time.
3. **Circle graph**: show parts of a whole, such as shares of a budget.
4. **Histogram**: show how numbers are spread across ranges (the distribution).
5. **Scatterplot**: show whether two number quantities are related.

Ask: Is it categories, time, parts of a whole, spread of one quantity, or two quantities together?

### Picking a graph

Which graph fits: the height and weight of 30 people, to see if taller people weigh more?

1. There are two number quantities for each person.
2. The question is about a relationship.
3. That calls for a scatterplot.

Answer: scatterplot. A histogram would show only one quantity, such as heights alone.

### A shop owner's data

A cafe owner records daily temperature and iced drinks sold. A scatterplot shows points rising from left to right. That is a positive association: hotter days go with more sales. She can stock more ice on hot days. She would use a line graph to see sales month by month, and a histogram to see how many days had 0-49, 50-99, or 100-149 sales.

### Graph types compared

| Graph | Best for | Example |
|---|---|---|
| Bar | Comparing categories | Sales by store |
| Line | Change over time | Monthly rent |
| Circle | Parts of a whole | Budget shares |
| Histogram | Spread of one set of numbers | Ages in ranges |
| Scatterplot | Link between two quantities | Age and income |

### Common mistakes

- **Reading a bar as a value, not a count.** In a histogram the height is how many values are in the range, not the value itself. Check the side axis label.
- **Forgetting to add bars.** For "how many are at least 20", add every bar from 20 up.
- **Mixing up skew direction.** Skew is named for the long tail, not the tall bar. A tail toward high numbers is skewed right.
- **Claiming cause.** A pattern in a scatterplot shows association only.
- **Using a histogram for two quantities.** A histogram shows one quantity; use a scatterplot for two.
- **Confusing bar graphs and histograms.** Histogram bars touch and show number ranges; bar graph bars show categories.

### Remember

A histogram counts values in ranges and shows the shape of one data set. A scatterplot shows how two quantities go together, but never proves cause. Pick the graph that matches the question.

### Recap

- Histogram bar height is the count in that interval; add bars for totals.
- Describe shape as symmetric, skewed right, skewed left, or by its peaks.
- A scatterplot point is an $(x, y)$ pair.
- Rising points mean positive, falling points mean negative, and no direction means no pattern.
- Association is not proof of cause.
- Bar: categories. Line: time. Circle: parts of a whole. Histogram: distribution. Scatterplot: relationship.

### Check your understanding

1. A histogram of ages has bar heights 6 (0-9), 10 (10-19), 8 (20-29), 4 (30-39). How many people are 20 or older?

   **A. $12$** (correct)
   B. $8$
   C. $18$
   D. $28$

   *Why:* Add the bars for 20-29 and 30-39: 8 + 4 = 12. Choosing 8 uses only one bar.

2. A histogram has its tallest bars on the left and a long tail stretching toward large values. How is it best described?

   **A. Skewed right** (correct)
   B. Skewed left
   C. Symmetric
   D. Skewed down

   *Why:* Skew is named by the long tail. The tail goes toward large values on the right, so it is skewed right. Skewed left would put the tail on the low side.

3. A scatterplot of car age ($x$) and resale price ($y$) has points falling from left to right. What does this show?

   **A. Older cars tend to have lower prices** (correct)
   B. Older cars tend to have higher prices
   C. Car age causes the price to fall
   D. There is no pattern

   *Why:* Falling points mean a negative association: as age rises, price tends to fall. Saying age causes the fall claims more than a scatterplot can prove.

4. A manager wants to see whether hours of overtime and number of errors are related for 40 workers. Which graph fits best?

   **A. Scatterplot** (correct)
   B. Circle graph
   C. Histogram
   D. Bar graph

   *Why:* There are two number quantities for each worker, and the question is about a relationship, so use a scatterplot. A histogram shows just one quantity.

5. A school wants to show how its yearly budget is split among teachers, buildings and supplies. Which graph fits best?

   **A. Circle graph** (correct)
   B. Line graph
   C. Scatterplot
   D. Histogram

   *Why:* A circle graph shows parts of a whole, which is what a budget split is. A line graph shows change over time, which is not asked here.

---

## 3.4 📊 Mean, Median, Mode and Range

*You will be able to find the mean, median, mode and range from lists, tables and graphs, and find a missing value that gives a stated mean.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 8.3 Mean, Median and Mode, https://openstax.org/books/contemporary-mathematics/pages/8-3-mean-median-and-mode; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 8.4 Range and Standard Deviation, https://openstax.org/books/contemporary-mathematics/pages/8-4-range-and-standard-deviation  

**Terms**

- **Mean**: The sum of the values divided by how many values there are, also called the average.
- **Median**: The middle value of a list put in order, or the average of the two middle values when the count is even.
- **Mode**: The value that occurs most often in a data set.
- **Range**: The largest value minus the smallest value.
- **Frequency**: The number of times a value appears in a data set.
- **Target mean**: The mean you want to reach, used to work out the total needed and so a missing value.

### Mean: the average

The **mean** is the sum of the values divided by how many values there are. It is what most people call the average.

1. Add all the values.
2. Count the values.
3. Divide the sum by the count.

$$\text{mean}=\frac{\text{sum of values}}{\text{number of values}}$$

### Finding a mean

Find the mean of 6, 9, 4, 11, 5.

1. Sum: $6+9+4+11+5=35$.
2. Count: 5 values.
3. Divide: $35\div 5=7$.

The mean is 7. On the TI-30XS, type 6 + 9 + 4 + 11 + 5 then ÷ 5 would only divide the last number, so use parentheses: ( 6 + 9 + 4 + 11 + 5 ) ÷ 5 ENTER.

### Median: the middle

The **median** is the middle value when the data is in order from smallest to largest.

1. Put the values in order. Do not skip this.
2. If the count is odd, the median is the middle value.
3. If the count is even, add the two middle values and divide by 2.

### Finding a median

Find the median of 12, 3, 9, 7, 15, 4.

1. Order: 3, 4, 7, 9, 12, 15.
2. There are 6 values, so take the two middle ones: 7 and 9.
3. Average them: $(7+9)\div 2=8$.

The median is 8. Note 8 is not in the list, and that is fine.

### Mode: the most common

The **mode** is the value that occurs most often.

1. Count how many times each value appears.
2. The value with the highest count is the mode.

If two values tie for most often, there are two modes. If every value appears the same number of times, there is no mode. Example: 2, 5, 5, 7, 7, 9 has modes 5 and 7. The list 1, 2, 3 has no mode.

### Range: the spread

The **range** is the largest value minus the smallest value.

$$\text{range}=\text{maximum}-\text{minimum}$$

For 3, 4, 7, 9, 12, 15 the range is $15-3=12$. The range shows the total spread, but it uses only two values, so one extreme value can change it a lot.

### Tables and graphs

A **frequency** is how many times a value appears. A frequency table lists each value with its frequency. Treat each value as repeated that many times.

1. For a graph, first read each value and its count from the graph.
2. Mean: multiply each value by its frequency, add these products, and divide by the total of the frequencies.
3. Median: find the total count, then count along the ordered values to the middle position.
4. Mode: the value with the largest frequency (the tallest bar).
5. Range: largest value minus smallest value that appears. Do not use the frequencies.

### Frequency table

Number of pets per household: 0 pets (3 homes), 1 pet (5 homes), 2 pets (4 homes), 3 pets (2 homes).

1. Total homes: $3+5+4+2=14$.
2. Mean: $(0\cdot3+1\cdot5+2\cdot4+3\cdot2)\div14=(0+5+8+6)\div14=19\div14\approx1.36$.
3. Median: 14 values, so average the 7th and 8th. The first 3 are 0s, the next 5 are 1s (positions 4 to 8). Both are 1, so the median is 1.
4. Mode: 1 has the highest frequency (5), so the mode is 1.
5. Range: $3-0=3$.

### Finding a missing value for a mean

A reverse problem gives the mean and asks for one unknown value.

1. Multiply the target mean by the count of all values (including the unknown). This is the total needed.
2. Add the known values.
3. Subtract the known sum from the total needed.

### Missing test score

Maria scored 78, 85, 90 and 82 on four tests. What must she score on a fifth test to have a mean of 85?

1. Total needed: $5\times85=425$.
2. Known sum: $78+85+90+82=335$.
3. Missing score: $425-335=90$.

Check: $(335+90)\div5=85$. She needs 90.

### Monthly electric bills

A household paid $\$60$, $\$55$, $\$70$, $\$55$ and $\$110$ for five months. The mean is $350\div5=\$70$, but the median is $\$60$ and the mode is $\$55$. The one high bill of $\$110$ pulls the mean up, so the median describes a typical month better.

### The four summaries

| Summary | What it is | Method |
|---|---|---|
| Mean | Average | Sum divided by count |
| Median | Middle value | Order, then pick middle or average the two middle |
| Mode | Most frequent | Count repeats; may be none or several |
| Range | Spread | Maximum minus minimum |

### Common mistakes

- **Not ordering before finding the median.** The middle of an unordered list is meaningless. Always sort first.
- **Forgetting to average the two middle values** when the count is even.
- **Using frequencies as values in a table.** In a table, the mode is the value, not its count. Also divide by the total count, not the number of rows.
- **Missing value: using the wrong count.** Multiply the target mean by all values, including the unknown.
- **Calculator without parentheses.** Add first, then divide the whole sum.

### Remember

Mean uses all values, median is the middle of the ordered list, mode is the most common, and range is largest minus smallest. For a missing value, find the total needed with mean times count, then subtract what you have.

### Recap

- Mean = sum ÷ count.
- Median = middle of ordered data; average the two middle values if the count is even.
- Mode = most frequent value; there can be two modes or none.
- Range = maximum − minimum.
- For tables and graphs, treat frequencies as repeats and weight each value by its count.
- Missing value = (target mean × count) − known sum.

### Check your understanding

1. What is the mean of 8, 12, 5, 10 and 15?

   **A. $10$** (correct)
   B. $12$
   C. $8$
   D. $50$

   *Why:* The sum is 50 and there are 5 values, so the mean is $50\div5=10$. The value 50 is only the sum, before dividing.

2. What is the median of 14, 3, 9, 20, 6, 11?

   **A. $10$** (correct)
   B. $9.5$
   C. $14.5$
   D. $9$

   *Why:* In order: 3, 6, 9, 11, 14, 20. The two middle values are 9 and 11, and their average is 10. Choosing 9 takes only one of the middle values.

3. Which value is a mode of 4, 7, 7, 9, 4, 2, 7, 4?

   **A. Both 4 and 7** (correct)
   B. Only 7
   C. Only 4
   D. There is no mode

   *Why:* The value 4 appears 3 times and 7 appears 3 times, which is the most often. So there are two modes. Choosing only 7 ignores the tie.

4. A shop's daily sales (in dollars) were 240, 180, 310, 275 and 205. What is the range?

   **A. $130$** (correct)
   B. $310$
   C. $180$
   D. $242$

   *Why:* The range is the largest minus the smallest: $310-180=130$. The number 242 is the mean, not the spread.

5. A table shows scores 1 (frequency 2), 2 (frequency 3), 3 (frequency 5). What is the mean score?

   **A. $2.3$** (correct)
   B. $2$
   C. $3.3$
   D. $6$

   *Why:* Total points: $1\cdot2+2\cdot3+3\cdot5=23$. Total count: $2+3+5=10$. Mean $=23\div10=2.3$. Averaging 1, 2, 3 gives 2, which ignores the frequencies.

6. Four test scores are 70, 82, 76 and 88. What score on a fifth test gives a mean of 80?

   **A. $84$** (correct)
   B. $80$
   C. $76$
   D. $82$

   *Why:* Total needed is $5\times80=400$. Known sum is $316$. The fifth score is $400-316=84$. Using 80 just repeats the target mean.

---

## 3.5 📊 Choosing and Comparing Data Summaries

*You will be able to pick the best measure of center for a real data set and predict how adding, removing or changing a value changes the mean, median, mode and range.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 8.3 Mean, Median and Mode, https://openstax.org/books/contemporary-mathematics/pages/8-3-mean-median-and-mode  
Hand corrections: 4 (TI-30XS: data opens the list editor; 2nd + data (stat) has 1-Var Stats; blank note filled; notes matched to options; blank note filled; notes matched to options; blank note filled; notes matched to options)

**Terms**

- **Mean**: The mean is the sum of all values divided by how many values there are.
- **Median**: The median is the middle value when the data are listed in order (or the average of the two middle values).
- **Mode**: The mode is the value that appears most often.
- **Outlier**: An outlier is a value that is unusually large or small compared with the rest of the data.
- **Resistant**: A summary is resistant if an outlier changes it very little; the median is resistant, the mean is not.
- **Range**: The range is the largest value minus the smallest value.

### Which center fits the data?

A **measure of center** is one number that describes a typical value. The three common ones are the mean (the sum divided by the count), the median (the middle value in order) and the mode (the most common value).

An **outlier** is a value far from the others. The mean uses every value, so an outlier pulls it toward the outlier. The median only depends on the middle position, so it barely moves.

How to choose:
1. Look for an outlier or a very lopsided set of values.
2. If there is one, the median usually describes a typical value better.
3. If the values are fairly even, the mean is good because it uses all the data.
4. If the data are categories (favorite color, shoe size sold) or the question asks 'what is most common', use the mode.

### Salaries with an outlier

Five employees earn $\$30{,}000$, $\$32{,}000$, $\$34{,}000$, $\$36{,}000$ and $\$218{,}000$ (the owner). Which center describes a typical pay best?

1. Mean: the sum is $350{,}000$. Divide by 5: $70{,}000$.
2. Median: the values are in order. The middle (3rd) value is $34{,}000$.
3. Compare: $70{,}000$ is higher than four of the five people earn. The owner's pay pulled it up.

Answer: the median, $\$34{,}000$, describes a typical pay best. On the TI-30XS, press data to type the values into list L1, then press 2nd, stat and choose 1-Var Stats to see the mean and the median.

### How changing data changes the summaries

Reason first, then calculate only if needed.

**Mean:** adding a value above the current mean raises the mean. Adding a value below it lowers it. A value equal to the mean leaves it unchanged. The farther the new value is from the mean, the bigger the change, and the more values there are, the smaller the change.

**Median:** adding or removing a value moves the median only to the next middle position. Making the largest value even larger does not change the median at all.

**Mode:** it changes only if the count of some value changes enough to make it the most common.

**Range:** it changes only if the new value is above the maximum or below the minimum (or if you remove the max or min). A value inside the current spread leaves the range unchanged.

If every value rises by the same amount, the mean, median and mode rise by that amount, but the range stays the same. If every value is multiplied by $k$, all four are multiplied by $k$ (for $k>0$).

### Predict, then check

Test scores: $70, 75, 80, 85, 90$. The mean is 80, the median is 80 and the range is 20. A student then adds a score of $100$.

1. Mean: 100 is above 80, so the mean rises. Check: sum $=400+100=500$, divided by 6 is about $83.3$.
2. Median: now 6 values, so average the 3rd and 4th: $(80+85)/2=82.5$. It rose, but less than the mean's change in size terms.
3. Mode: no value repeats, so there is still no mode.
4. Range: 100 is a new maximum, so the range becomes $100-70=30$.

Answer: the mean is about 83.3, the median is 82.5 and the range is 30.

### Removing an outlier

Home prices (thousands): $200, 210, 220, 230, 1000$. The mean is $372$ and the median is $220$. Remove the $1000$.

1. New data: $200, 210, 220, 230$.
2. Mean: $860/4=215$. It dropped a lot, from 372 to 215.
3. Median: $(210+220)/2=215$. It moved only from 220 to 215.
4. Range: from $800$ down to $30$.

Answer: removing the outlier changes the mean and range greatly and the median slightly.

### Reading a news headline

A town reports 'average rent is $\$2{,}400$'. Most apartments rent for about $\$1{,}500$, but a few luxury towers rent for over $\$9{,}000$. The mean was pulled up by those few high values. A renter looking for a typical price should ask for the median, which would be near $\$1{,}500$. A landlord who wants rents to look high may quote the mean.

### Mean, median and mode compared

| Measure | Best used when | Effect of an outlier | Can it be a non-data value? |
|---|---|---|---|
| Mean | Data are fairly even; total matters | Pulled strongly toward it | Yes |
| Median | Outliers or lopsided data | Barely changes | Sometimes (average of two middles) |
| Mode | Categories; most common item | Usually none | No, always a data value |
| Range | Describing total spread | Changes strongly | Yes |

### Common mistakes

- **Using the mean with a big outlier.** It gives a number that few values are near. Check for outliers first and prefer the median.
- **Thinking the median changes when the maximum grows.** The median depends on position, not size, so it stays the same.
- **Forgetting to sort before finding the median.** Always order the data first.
- **Saying the range changes whenever a value is added.** It changes only when the new value is outside the current minimum and maximum.
- **Using the mode for number data without thinking.** The mode may be a rare repeated value that says little about the center. Use it for 'most common' questions.
- **Assuming adding a value always raises the mean.** It raises it only if the value is above the current mean.

### Remember

The mean follows outliers, while the median resists them, so use the median when there is an unusually large or small value. To predict a change, ask where the new value sits compared with the mean, the middle and the minimum and maximum.

### Recap

- Mean: sum divided by count; pulled by outliers.
- Median: middle value; resists outliers.
- Mode: most common value; best for categories.
- Use the median for lopsided data with outliers and the mean for even data.
- Adding a value above the mean raises the mean; below lowers it.
- The median moves only a little to the next middle position.
- The range changes only if a new maximum or minimum appears or is removed.
- Adding the same amount to every value shifts the center but not the range.

### Check your understanding

1. Five houses sold for $\$180$k, $\$190$k, $\$200$k, $\$210$k and $\$900$k. Which measure best describes a typical sale price?

   **A. The median, $\$200$k, because the $\$900$k sale pulls the mean up** (correct)
   B. The mean, $\$336$k, because it uses every sale
   C. The range, $\$720$k, because it shows the spread
   D. The mode, because it is always the most reliable

   *Why:* The $\$900$k value is an outlier. The median ignores its size and gives $\$200$k, which is close to most sales. The mean of $\$336$k is higher than four of the five sales, so it is misleading.

2. A shoe store wants to know which size to stock the most of. Which summary of last month's sizes sold answers this best?

   **A. Mode** (correct)
   B. Mean
   C. Median
   D. Range

   *Why:* The mode is the most common size, which is exactly what the store needs. A mean such as 8.3 might not even be a real shoe size, and the median only gives the middle size.

3. Scores are $4, 6, 8, 10, 12$. The largest score is changed from $12$ to $40$. What happens?

   **A. The mean and range change, but the median stays $8$** (correct)
   B. The mean, median and range all change
   C. Only the range changes
   D. Nothing changes because 4 values are unchanged

   *Why:* The mean rises from 8 to 13.6 and the range grows from 8 to 36. The median is the middle value, still 8. Saying the median changes confuses position with size.

4. Five values have a mean of $20$. A sixth value of $20$ is added. What is the new mean?

   **A. $20$** (correct)
   B. $40$
   C. $24$
   D. $16$

   *Why:* The total was 100. Adding 20 makes 120, and $120/6=20$. A value equal to the mean leaves the mean unchanged. Choosing 24 treats it as if the mean rose.

5. Data: $10, 12, 14, 16, 18$. A new value of $15$ is added. Which statement is true?

   **A. The range stays $8$ and the median becomes $14.5$** (correct)
   B. The range becomes $9$ and the median stays $14$
   C. The range stays $8$ and the median stays $14$
   D. The range becomes $5$ and the median becomes $15$

   *Why:* 15 lies between 10 and 18, so the range stays 8. Six values in order are 10, 12, 14, 15, 16, 18, so the median is $(14+15)/2=14.5$. Saying it stays 14 forgets the middle moves when the count is even.

---

## 3.6 📊 Standard Deviation: Measuring Spread

*Explain what standard deviation measures and decide which data set or graph has the larger spread without calculating.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 8.4 Range and Standard Deviation, https://openstax.org/books/contemporary-mathematics/pages/8-4-range-and-standard-deviation  

**Terms**

- **Mean**: The average of a data set: the sum of the values divided by how many values there are.
- **Standard deviation**: A number that tells how far values typically are from the mean.
- **Spread**: How much the values in a data set differ from each other and from the mean.
- **Range**: The largest value minus the smallest value in a data set.
- **Histogram**: A bar graph where each bar shows how many values fall in an interval.

### What standard deviation means

The **mean** is the average of a data set. But two data sets can have the same mean and still look very different. **Spread** describes how scattered the values are.

**Standard deviation** measures spread. It tells how far values typically are from the mean. You do not need to calculate it for this exam. You only need to know what it means.

1. A small standard deviation means values are close to the mean.
2. A large standard deviation means values are far from the mean.
3. A standard deviation of $0$ means all values are equal. Nothing is spread out.

Standard deviation is never negative.

### Which list is more spread out?

Two lists both have mean $10$.

List A: $9, 10, 10, 11$
List B: $2, 8, 12, 18$

Step 1: Check the mean. List A: $40/4=10$. List B: $40/4=10$. The means are equal.

Step 2: See how far values are from $10$. In A they are $1$ or $0$ away. In B they are $8$, $2$, $2$, $8$ away.

Step 3: List B values are farther from the mean.

Answer: List B has the larger standard deviation.

### Comparing spread without calculating

To compare two data sets, first find the center. Then ask which one is more scattered around it.

1. Look for values bunched near the mean (small standard deviation) or far from it (large).
2. The **range** (largest minus smallest) is a quick clue. A much bigger range usually means a bigger standard deviation.
3. In a **histogram**, bars piled up near the center mean a small standard deviation. Bars spread out toward both ends, or tall bars far from the center, mean a large one.

The height of the graph does not matter. Only how far the values lie from the center matters.

### Comparing two histograms

Two histograms show test scores, both centered at $70$.

Histogram 1: most scores are in the bars from $65$ to $75$.
Histogram 2: scores are about equal in every bar from $40$ to $100$.

Step 1: Both are centered at $70$.
Step 2: Histogram 1 has values close to $70$. Its range is small.
Step 3: Histogram 2 has values far from $70$. Its range is large.

Answer: Histogram 2 has the larger standard deviation.

### Two delivery drivers

Two drivers both average $30$ minutes per delivery. Driver X's times are always between $28$ and $32$ minutes. Driver Y's times range from $10$ to $50$ minutes. Driver X has the smaller standard deviation, so X is more predictable. If you must plan for a customer to be home, choose X.

### Small vs. large standard deviation

| Feature | Small standard deviation | Large standard deviation |
|---|---|---|
| Values | Close to the mean | Far from the mean |
| Histogram | Bunched near center | Spread out wide |
| Range | Usually small | Usually large |
| Consistency | Very consistent | Very variable |
| Special case | $0$: all values equal | No upper limit |

### Common mistakes

- **Thinking a bigger mean means a bigger standard deviation.** The mean is the center, not the spread. Compare distances from the center instead.
- **Judging by graph height.** A tall bar only means many values. Look at how wide the data spreads.
- **Thinking the standard deviation of equal values is the mean.** If all values are equal, it is $0$.
- **Thinking it can be negative.** Spread cannot be below $0$.
- **Thinking more data means more spread.** The number of values does not decide the spread.

### Remember

Standard deviation measures how far values typically are from the mean. Bigger means more spread out, and $0$ means all values are equal.

### Recap

- The mean is the center; standard deviation is the typical distance from it.
- Small standard deviation: values bunched near the mean.
- Large standard deviation: values scattered far from the mean.
- Standard deviation is $0$ only when all values are equal, and is never negative.
- To compare data sets, look at how far values lie from the center, using the range or the shape of a histogram.
- Height of bars and size of the mean do not decide spread.

### Check your understanding

1. What does the standard deviation of a data set measure?

   **A. How far values typically are from the mean** (correct)
   B. How large the mean of the values is
   C. The difference between the largest and smallest values
   D. How many values are in the data set

   *Why:* Standard deviation tells the typical distance of values from the mean. The range is the largest minus the smallest, which is a different measure.

2. A data set has a standard deviation of $0$. What must be true?

   **A. All values in the set are equal** (correct)
   B. The mean of the set is $0$
   C. The set has only one value or more than ten
   D. The values are spread evenly

   *Why:* No spread means every value equals the mean, so all values are equal. A mean of $0$ is possible, but it does not force a standard deviation of $0$.

3. Set P is $20, 20, 21, 19$. Set Q is $5, 15, 25, 35$. Which statement is correct?

   **A. Q has the larger standard deviation** (correct)
   B. P has the larger standard deviation
   C. They have equal standard deviations
   D. Q has the smaller standard deviation because its mean is bigger

   *Why:* Q's values are far from its mean of $20$, and its range is $30$. P's values are all within $1$ of $20$. Both means are $20$, so the mean does not matter here.

4. Two histograms of quiz scores both center at $50$. Histogram A has its tallest bars at $48$ to $52$. Histogram B has bars of equal height from $10$ to $90$. Which has the larger standard deviation?

   **A. B, because its scores are farther from $50$** (correct)
   B. A, because it has taller bars
   C. They are equal because the centers match
   D. A, because its scores are close to $50$

   *Why:* B's scores lie far from the center, so its spread is larger. Tall bars in A only mean many scores bunch near $50$, which gives a small standard deviation.

---

## 3.7 🔔 The Normal Curve and the 68-95-99.7 Rule

*Recognize a normal curve and use the 68-95-99.7 rule to reason about where a value sits and what share of data lies above or below it.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 8.6 The Normal Distribution, https://openstax.org/books/contemporary-mathematics/pages/8-6-the-normal-distribution; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 8.7 Applications of the Normal Distribution, https://openstax.org/books/contemporary-mathematics/pages/8-7-applications-of-the-normal-distribution  

**Terms**

- **normal curve**: A smooth, bell-shaped, symmetric curve that describes how many kinds of data are spread out.
- **mean**: The average of the data, which sits at the center of a normal curve.
- **standard deviation**: A number that tells how far values typically lie from the mean; a larger one makes a wider, flatter curve.
- **symmetric**: Having two halves that are mirror images of each other.
- **68-95-99.7 rule**: For normal data, about 68%, 95% and 99.7% of values lie within 1, 2 and 3 standard deviations of the mean.

### The normal curve

A **normal curve** is a smooth, bell-shaped curve. It is tallest in the middle and falls off evenly on both sides. Think of a histogram with many thin bars, where the top edge looks like a bell.

The curve is **symmetric**: the left half is a mirror image of the right half. Because of this, the **mean**, the median and the mode are all at the center, at the same spot. Half of the data is below the center and half is above it.

Two numbers describe the curve:
1. The mean tells where the center is. Changing the mean slides the bell left or right.
2. The **standard deviation** tells how spread out the data is. A small standard deviation gives a tall, narrow bell. A large one gives a short, wide bell.

Many real measurements are roughly normal, such as adult heights or test scores. Not all data is: income, for example, is lopsided and not bell-shaped.

### The 68-95-99.7 rule

The **68-95-99.7 rule** tells how data is spread around the mean of a normal curve. We measure distance in standard deviations (SD).

1. About 68% of values lie within 1 SD of the mean.
2. About 95% lie within 2 SD of the mean.
3. About 99.7% lie within 3 SD of the mean.

Because the curve is symmetric, split these shares evenly. Within 1 SD, 34% is above the mean and 34% is below it. The leftover data is in the tails, the thin ends. For example, 100% - 95% = 5% lies farther than 2 SD away, so about 2.5% is in each tail.

To find the share above or below a value: find how many SD it is from the mean, add up the pieces, and use the fact that each half of the curve holds 50%. You do not need a table; this rule is an approximation.

### Share above a value

Test scores are normal with mean 70 and SD 10. About what percent of scores are above 90?

1. Find the distance: 90 - 70 = 20, which is 2 SD above the mean.
2. Within 2 SD, about 95% of scores lie, so about 5% lie outside.
3. The outside part is split evenly between the two tails, so 5% / 2 = 2.5%.

Answer: about 2.5% of scores are above 90.

### Share below a value

Heights are normal with mean 66 inches and SD 3 inches. About what percent of people are shorter than 63 inches?

1. 63 is 3 inches below the mean, which is 1 SD below.
2. About 68% lie within 1 SD, so about 32% lie outside.
3. Split the outside evenly: 16% in each tail.

Answer: about 16% are shorter than 63 inches.

### Factory quality check

A machine fills bags with a mean of 500 grams and an SD of 4 grams, and the fills are normal. A bag weighing 512 grams is 12 grams above the mean, or 3 SD. Only about 0.3% of bags are that far from the mean in either direction, so about 0.15% are that heavy. The manager sees this bag is very unusual and checks the machine.

### The rule at a glance

| Distance from mean | Share of data inside | Share outside (both tails) | Share in one tail |
|---|---|---|---|
| 1 SD | about 68% | about 32% | about 16% |
| 2 SD | about 95% | about 5% | about 2.5% |
| 3 SD | about 99.7% | about 0.3% | about 0.15% |

### Common mistakes

- **Giving both tails as one tail.** The 5% outside 2 SD is split between two tails. Halve it for "above" or "below".
- **Thinking the SD is a data value.** It is a distance. Count steps of SD from the mean.
- **Using the rule for any data.** It is for roughly normal, bell-shaped data.
- **Thinking a wide curve has a different center.** A bigger SD spreads the curve; only the mean moves the center.
- **Treating 68% as all values near the mean.** 68% is within 1 SD only; 95% needs 2 SD.

### Remember

A normal curve is a symmetric bell centered at the mean, with its width set by the standard deviation. Measure a value's distance from the mean in standard deviations, then use 68%, 95% and 99.7% and the symmetry to find the share of data.

### Recap

- The normal curve is bell-shaped and symmetric.
- Mean, median and mode are all at the center.
- The mean sets the center; the SD sets the spread.
- About 68%, 95% and 99.7% of data lie within 1, 2 and 3 SD of the mean.
- Tails are split evenly, so each side holds half of what is outside.
- Count how many SD a value is from the mean to judge how unusual it is.

### Check your understanding

1. Data follow a normal curve. Which statement about the center is true?

   **A. The mean, median and mode are all at the center** (correct)
   B. The mean is at the center but the mode is at the right
   C. The median is at the center but the mean is to the left
   D. The mode is at the center but the median is to the right

   *Why:* A normal curve is symmetric, so the mean, median and mode are all at the same center point. Placing the mode off to the side would make the curve lopsided, which a normal curve is not.

2. Two normal curves have the same mean, but curve B is much wider and flatter than curve A. What is true?

   **A. Curve B has the larger standard deviation** (correct)
   B. Curve B has the larger mean
   C. Curve B has the smaller standard deviation
   D. Curve B has a different center than curve A

   *Why:* A wider, flatter bell means data is more spread out, so the standard deviation is larger. The center is the same because the means are equal.

3. Scores are normal with mean 100 and SD 15. About what percent of scores are between 70 and 130?

   **A. 95%** (correct)
   B. 68%
   C. 99.7%
   D. 47.5%

   *Why:* 70 and 130 are each 30 from 100, which is 2 SD. About 95% lie within 2 SD. The 68% answer uses only 1 SD.

4. Wait times are normal with mean 20 minutes and SD 4 minutes. About what percent of waits are longer than 28 minutes?

   **A. 2.5%** (correct)
   B. 5%
   C. 16%
   D. 32%

   *Why:* 28 is 8 minutes above the mean, which is 2 SD. About 5% lie outside 2 SD, and half of that, 2.5%, is in the upper tail. The 5% answer counts both tails.

5. Weights are normal with mean 50 kg and SD 5 kg. About what percent of weights are below 45 kg?

   **A. 16%** (correct)
   B. 34%
   C. 32%
   D. 68%

   *Why:* 45 is 1 SD below the mean. About 68% lie within 1 SD, so 32% lie outside, and half of that, 16%, is below. The 32% answer counts both tails.

---

## 4.1 💯 Percents: Part, Percent and Whole

*Convert between percents, decimals and fractions, and solve the three kinds of percent problems: finding the part, the percent, or the whole.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 6.1 Understanding Percent, https://openstax.org/books/contemporary-mathematics/pages/6-1-understanding-percent  

**Terms**

- **percent**: A percent is a number out of 100, written with the symbol %.
- **percent of an amount**: The part you get by changing the percent to a decimal and multiplying by the whole.
- **part**: The piece of the whole that the percent describes.
- **whole**: The full amount, which is 100% and the number that follows 'of'.
- **percent equation**: The relationship part = percent × whole, with the percent written as a decimal.

### What percent means

**Percent** means 'per hundred'. So $45\%$ means $45$ out of $100$, or $\frac{45}{100}$.

**Percent to decimal:** move the decimal point 2 places left (drop the % sign). $45\% = 0.45$ and $7\% = 0.07$ and $120\% = 1.2$.

**Percent to fraction:** write it over 100, then simplify. $45\% = \frac{45}{100} = \frac{9}{20}$.

**Decimal to percent:** move the point 2 places right and add %. $0.3 = 30\%$ and $0.025 = 2.5\%$.

**Fraction to percent:** divide top by bottom to get a decimal, then convert. $\frac{3}{8} = 0.375 = 37.5\%$.

### Converting

Write $35\%$ as a decimal and fraction, and $\frac{3}{5}$ as a percent.

1. $35\% = 0.35$.
2. $35\% = \frac{35}{100} = \frac{7}{20}$.
3. $\frac{3}{5} = 3 \div 5 = 0.6$.
4. $0.6 = 60\%$.

Answer: $0.35$, $\frac{7}{20}$, and $60\%$.

### Finding a percent of an amount

The **whole** is the full amount. The **part** is the piece you want. In math, 'of' means multiply.

1. Change the percent to a decimal.
2. Multiply it by the whole.

$$\text{part} = \text{percent} \times \text{whole}$$

### 15% of 80

1. $15\% = 0.15$.
2. $0.15 \times 80 = 12$.

On the TI-30XS press: 0.15 × 80 enter. Answer: $12$.

### What percent is one number of another

To find the percent, divide the part by the whole, then change the decimal to a percent.

1. Find the part and the whole (the whole follows 'of').
2. Compute $\text{part} \div \text{whole}$.
3. Move the point 2 places right and add %.

$$\text{percent} = \frac{\text{part}}{\text{whole}}$$

### 12 is what percent of 48

1. Part is $12$, whole is $48$.
2. $12 \div 48 = 0.25$.
3. $0.25 = 25\%$.

On the TI-30XS press: 12 ÷ 48 enter. Answer: $25\%$.

### Finding the whole

If you know the part and the percent, solve $\text{part} = \text{percent} \times \text{whole}$ for the whole. Divide both sides by the percent (as a decimal).

$$\text{whole} = \frac{\text{part}}{\text{percent}}$$

### 30 is 20% of what number

1. $20\% = 0.20$.
2. $0.20 \times \text{whole} = 30$.
3. $\text{whole} = 30 \div 0.20 = 150$.

Check: $0.20 \times 150 = 30$. Answer: $150$.

### Deciding which question is asked

Every percent problem has three pieces: part, percent, whole. One is missing. Find it.

1. The percent has the % sign or the word 'percent'.
2. The whole usually comes after 'of' or is the total, original or full amount.
3. The part is the piece, share or amount compared to the whole.
4. Missing part: multiply. Missing percent: part ÷ whole. Missing whole: part ÷ percent.

### Word problem

A worker saves $\$180$ from a paycheck of $\$900$. What percent is saved?

1. Whole is the paycheck, $900$. Part is the savings, $180$. The percent is missing.
2. $180 \div 900 = 0.2$.
3. $0.2 = 20\%$.

Answer: $20\%$.

### Sale at the store

A jacket has a sale discount of $25\%$ and you saved $\$30$. What was the original price? The part is $30$, the percent is $0.25$, and the whole is missing. $30 \div 0.25 = 120$. The original price was $\$120$.

### Three percent questions

| Missing | Example | Method |
|---|---|---|
| Part | What is 15% of 80? | $0.15 \times 80$ |
| Percent | 12 is what % of 48? | $12 \div 48$, then convert to % |
| Whole | 30 is 20% of what? | $30 \div 0.20$ |

### Common mistakes

- Using $5\%$ as $0.5$. Move the point two places: $5\% = 0.05$.
- Dividing the whole by the part. For a percent, the part goes on top.
- Multiplying to find the whole. When the whole is missing, divide the part by the percent.
- Forgetting to convert to a percent at the end. $0.25$ is $25\%$.
- Mixing up part and whole. The whole follows 'of' or is the total.

### Remember

Every percent problem is $\text{part} = \text{percent} \times \text{whole}$ with one piece missing. Work out which piece is missing, then multiply or divide to find it.

### Recap

- Percent means out of 100; move the decimal point 2 places to change between percent and decimal.
- Percent of an amount: decimal × whole.
- What percent: part ÷ whole, then convert to a percent.
- Whole: part ÷ percent (as a decimal).
- In word problems, identify the part, percent and whole first.

### Check your understanding

1. What is $6\%$ written as a decimal?

   A. $0.6$
   **B. $0.06$** (correct)
   C. $6.0$
   D. $0.006$

   *Why:* Percent means per hundred, so $6\% = 6/100 = 0.06$. Choosing 0.6 moves the point only one place.

2. What is $35\%$ of $60$?

   **A. $21$** (correct)
   B. $17.1$
   C. $2.1$
   D. $25$

   *Why:* $0.35 \times 60 = 21$. Getting 2.1 comes from using 0.035 instead of 0.35.

3. A student answered $18$ of $24$ questions correctly. What percent is that?

   A. $133\%$
   B. $25\%$
   **C. $75\%$** (correct)
   D. $18\%$

   *Why:* $18 \div 24 = 0.75 = 75\%$. Choosing 133% comes from dividing the whole by the part.

4. $45$ is $30\%$ of what number?

   A. $13.5$
   B. $135$
   **C. $150$** (correct)
   D. $75$

   *Why:* $45 \div 0.30 = 150$. Choosing 13.5 comes from multiplying $45 \times 0.30$ instead of dividing.

5. A store has $\$40$ in sales tax collected, which is $8\%$ of its sales. What were the total sales?

   A. $\$3.20$
   B. $\$32$
   C. $\$320$
   **D. $\$500$** (correct)

   *Why:* The whole is missing: $40 \div 0.08 = 500$. Choosing 3.20 multiplies the part by the percent.

---

## 4.2 📈 Percent Increase and Decrease

*You will be able to find a percent change, find a new value after a percent change, and work out the result of repeated changes.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 6.1 Understanding Percent, https://openstax.org/books/contemporary-mathematics/pages/6-1-understanding-percent  

**Terms**

- **Percent change**: The change in a value shown as a percent of the old (starting) value.
- **Old value**: The starting amount, which is always the base you divide by.
- **Growth factor**: The number you multiply by to apply a change: 1 + r for an increase or 1 - r for a decrease, where r is the percent written as a decimal.
- **Repeated percent changes**: Several percent changes one after another, where each applies to the result of the one before.

### Percent change

Percent change tells how much a value went up or down compared with where it started. The starting value is the **old value**. It is always the base.

1. Subtract: change = new - old.
2. Divide the change by the old value.
3. Multiply by 100 to make a percent.
4. A positive answer is an increase. A negative answer is a decrease.

$$\text{percent change}=\frac{\text{new}-\text{old}}{\text{old}}\times 100\%$$

### Finding a percent change

A phone cost $\$250$ and now costs $\$200$. Find the percent change.

1. Change: $200-250=-50$.
2. Divide by the old value: $-50\div 250=-0.2$.
3. Percent: $-0.2\times100=-20\%$.

Answer: a $20\%$ decrease. On the TI-30XS press: ( 200 - 250 ) ÷ 250 ENTER, which gives -0.2.

### New value after a percent change

Often you know the percent and need the new value. Write the percent as a decimal $r$ (for example $15\%=0.15$).

1. For an increase, multiply the old value by $1+r$.
2. For a decrease, multiply the old value by $1-r$.

The number $1+r$ or $1-r$ is the **growth factor**. It does the change in one step. A $15\%$ rise has factor $1.15$. A $15\%$ drop has factor $0.85$.

### Price after a discount and a raise

A jacket costs $\$60$. It is marked down $25\%$. Find the sale price.

1. $r=0.25$, and it is a decrease, so the factor is $1-0.25=0.75$.
2. $60\times0.75=45$.

Answer: $\$45$. Now a wage of $\$18$ per hour rises $5\%$: factor $1.05$, and $18\times1.05=18.90$, so the new wage is $\$18.90$.

### Repeated percent changes

When changes happen one after another, each applies to the new value left by the one before. So you do not add the percents. You multiply the factors.

1. Write the factor for each change.
2. Multiply the starting value by all the factors.

Example: a $20\%$ rise then a $20\%$ fall. The factors are $1.2$ and $0.8$, and $1.2\times0.8=0.96$. The end value is $96\%$ of the start, a $4\%$ loss. The fall of $20\%$ is taken from a bigger number than the rise was, so it removes more than the rise added.

### Rise then fall

A stock is worth $\$100$. It rises $20\%$, then falls $20\%$. Find the final value.

1. After the rise: $100\times1.2=120$.
2. After the fall: $120\times0.8=96$.
3. Check with one step: $100\times1.2\times0.8=96$.

Answer: $\$96$, which is $4\%$ below the start, not back at $\$100$.

### Your paycheck and rent

Your hours are cut so your pay falls $10\%$. Later your boss gives you a $10\%$ raise. You might expect your old pay back. With pay of $\$1000$: $1000\times0.9=900$, then $900\times1.1=990$. You are still $\$10$ short, because the raise was figured on the smaller amount.

### Rules side by side

| Task | Method | Example |
|---|---|---|
| Percent change | (new - old) ÷ old × 100 | 80 to 92 is +15% |
| Increase by r | old × (1 + r) | 50 up 10%: 50 × 1.1 |
| Decrease by r | old × (1 - r) | 50 down 10%: 50 × 0.9 |
| Repeated changes | multiply the factors | +20% then -20%: 1.2 × 0.8 = 0.96 |

### Common mistakes

- **Dividing by the new value.** The base is always the old value. Ask which number came first.
- **Using $r$ instead of $1\pm r$.** Multiplying $60$ by $0.25$ gives the discount, not the sale price. Use $0.75$ for the price.
- **Adding percents in repeated changes.** $+20\%$ and $-20\%$ do not make $0\%$. Multiply the factors.
- **Thinking a rise and equal fall cancel.** They apply to different bases, so the result is lower than the start.
- **Forgetting to label the answer.** Say increase or decrease.

### Remember

Percent change is always measured against the old value. To apply a change, multiply by $1+r$ or $1-r$, and for several changes multiply all the factors.

### Recap

- Percent change $=\dfrac{\text{new}-\text{old}}{\text{old}}\times100\%$.
- Positive means increase, negative means decrease.
- New value $=$ old $\times(1\pm r)$.
- Repeated changes multiply: do not add the percents.
- A $20\%$ rise then $20\%$ fall gives factor $0.96$, a $4\%$ loss.

### Check your understanding

1. A monthly bill went from $\$40$ to $\$50$. What is the percent increase?

   **A. $25\%$** (correct)
   B. $20\%$
   C. $10\%$
   D. $80\%$

   *Why:* The rise is $10$, and $10\div40=0.25$, or $25\%$. Choosing $20\%$ divides by the new value $50$, but the base must be the old value.

2. A $\$80$ coat is reduced by $30\%$. What is the new price?

   **A. $\$56$** (correct)
   B. $\$24$
   C. $\$104$
   D. $\$50$

   *Why:* The factor is $1-0.30=0.70$, and $80\times0.7=56$. The value $24$ is only the amount of the discount, not the new price.

3. A value of $\$200$ rises $50\%$ and then falls $50\%$. What is the final value?

   **A. $\$150$** (correct)
   B. $\$200$
   C. $\$100$
   D. $\$50$

   *Why:* $200\times1.5=300$, then $300\times0.5=150$. The answer $200$ wrongly assumes the changes cancel, but the fall is taken from the larger value.

4. A price rises $10\%$ in year one and rises $10\%$ again in year two. What is the total percent increase over the two years?

   **A. $21\%$** (correct)
   B. $20\%$
   C. $10\%$
   D. $1\%$

   *Why:* The factor is $1.1\times1.1=1.21$, so the total rise is $21\%$. Adding the percents to get $20\%$ ignores that year two's rise applies to the larger price.

---

## 4.3 🏷️ Markups, Discounts and Sales Tax

*Find selling prices, sale prices and totals with tax, combine several steps, and work backward to an original price or rate.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 6.2 Discounts, Markups, and Sales Tax, https://openstax.org/books/contemporary-mathematics/pages/6-2-discounts-markups-and-sales-tax  

**Terms**

- **Markup**: The amount a seller adds to the cost, usually given as a percent of the cost.
- **Selling price**: The price the customer pays before tax, equal to cost plus markup.
- **Discount**: The amount taken off the original price, usually given as a percent of the original price.
- **Sale price**: The price after the discount is taken off.
- **Successive discounts**: Two or more discounts applied one after another, each to the latest price.
- **Single equivalent discount**: The one discount rate that gives the same final price as the successive discounts.
- **Sales tax**: A percent of the price that is added at the register.
- **Combined factor**: The product of all the price factors, such as 0.80 and 1.06, used in one step.

### Markup and selling price

A store buys an item at a **cost** and adds a **markup**, a percent of the cost. The result is the **selling price**.

1. Change the rate to a decimal: $25\%=0.25$.
2. Markup $=$ cost $\times$ rate.
3. Selling price $=$ cost $+$ markup.

Shortcut: selling price $=$ cost $\times(1+\text{rate})$. A 25% markup means multiply by $1.25$.

### Finding a selling price

A shop pays $\$40$ for a jacket and marks it up 35%.

1. Markup: $40\times0.35=14$.
2. Selling price: $40+14=54$.

Check with the shortcut: $40\times1.35=54$.

Answer: $\$54$. On the TI-30XS press 40 × 1.35 enter.

### Discounts and sale price

A **discount** is a percent of the original price that is taken off. The **sale price** is what is left.

1. Discount $=$ original $\times$ rate.
2. Sale price $=$ original $-$ discount.

Shortcut: sale price $=$ original $\times(1-\text{rate})$. For 30% off, multiply by $0.70$.

### Finding a sale price

A $\$120$ coat is 30% off.

1. Discount: $120\times0.30=36$.
2. Sale price: $120-36=84$.

Shortcut: $120\times0.70=84$.

Answer: $\$84$.

### Successive discounts

When there are two discounts, the second applies to the already reduced price. So you multiply the price factors. You do not add the percents.

1. Turn each discount into a factor: 20% off is $0.80$, 10% off is $0.90$.
2. Multiply: $0.80\times0.90=0.72$.
3. The single equivalent discount is $1-0.72=0.28$, or 28%, not 30%.

### Two discounts

A $\$200$ TV is 20% off, then an extra 10% off the sale price.

1. After 20%: $200\times0.80=160$.
2. After 10%: $160\times0.90=144$.

One step: $200\times0.72=144$.

Answer: $\$144$, which equals 28% off in total.

### Sales tax and total price

**Sales tax** is a percent of the price, added at the register.

1. Tax $=$ price $\times$ tax rate.
2. Total $=$ price $+$ tax, or price $\times(1+\text{rate})$.

In a shopping problem, take the discounts first. Then add tax to the discounted price.

### Discount then tax

A $\$50$ pair of shoes is 20% off, and sales tax is 8%.

1. Sale price: $50\times0.80=40$.
2. Tax: $40\times0.08=3.20$.
3. Total: $40+3.20=43.20$.

Answer: $\$43.20$.

### Working backward

If you know the final price, divide by the combined factor to get the original.

1. Write each step as a factor: markup 25% is $1.25$, discount 20% is $0.80$, tax 6% is $1.06$.
2. Multiply the factors together.
3. Original $=$ final price $\div$ combined factor.

To find an unknown rate from two prices: rate $=\dfrac{\text{change}}{\text{original}}$. The change is the difference between the two prices.

### Backward and rate problems

**A.** A sale price of $\$68$ is after 15% off. Find the original.

1. Factor: $1-0.15=0.85$.
2. Original: $68\div0.85=80$.

Answer: $\$80$.

**B.** An item costing $\$60$ sells for $\$75$. Find the markup rate.

1. Markup: $75-60=15$.
2. Rate: $15\div60=0.25$.

Answer: 25% of cost.

### Checking a receipt

You pay $\$31.80$ for a lamp, and the tax rate is 6%. What was the price before tax?

The total is price $\times1.06$. So price $=31.80\div1.06=30$. The lamp cost $\$30$ and the tax was $\$1.80$.

### Factors at a glance

| Situation | Factor | Example |
|---|---|---|
| Markup $r$ on cost | $1+r$ | 40% gives $1.40$ |
| Discount $r$ | $1-r$ | 40% gives $0.60$ |
| Sales tax $r$ | $1+r$ | 7% gives $1.07$ |
| Two discounts | multiply factors | $0.80\times0.90=0.72$ |
| Work backward | divide by factor | $68\div0.85=80$ |

### Common mistakes

- Adding discounts: 20% then 10% is 28% off, not 30%. The second discount applies to a smaller price.
- Taking a percent of the wrong price: markup uses the cost, and a discount uses the original price.
- Working backward by taking the percent off the final price. Divide by the factor instead. For example, $68\div0.85$, not $68+15\%$ of 68.
- Adding tax before the discount. Discount first, then tax, unless the problem says otherwise.
- Finding a rate by dividing by the new price. Divide by the starting price.

### Remember

Turn every step into a factor: $1+r$ for markup and tax, $1-r$ for a discount. Multiply the factors going forward, and divide by the product going backward.

### Recap

- Selling price $=$ cost $\times(1+\text{markup rate})$.
- Sale price $=$ original $\times(1-\text{discount rate})$.
- Successive discounts multiply their factors, so they are not added.
- Total $=$ price $\times(1+\text{tax rate})$, and tax goes on the discounted price.
- To work backward, divide by the combined factor.
- To find a rate, divide the change by the original.

### Check your understanding

1. A store buys a lamp for $\$80$ and uses a 40% markup on cost. What is the selling price?

   **A. $\$112$** (correct)
   B. $\$32$
   C. $\$120$
   D. $\$128$

   *Why:* Markup is $80\times0.40=32$, so the price is $80+32=112$. Choosing $\$32$ gives only the markup amount.

2. A $\$150$ bike is on sale for 30% off. What is the sale price?

   A. $\$45$
   B. $\$120$
   **C. $\$105$** (correct)
   D. $\$195$

   *Why:* Multiply by $0.70$: $150\times0.70=105$. Choosing $\$45$ gives the discount, not the price after it.

3. A $\$250$ item is 20% off, then 20% off the new price. What is the final price?

   A. $\$150$
   **B. $\$160$** (correct)
   C. $\$100$
   D. $\$200$

   *Why:* $250\times0.80\times0.80=160$. Treating it as 40% off gives $\$150$, but the second 20% is taken from a smaller price.

4. A $\$90$ jacket is 10% off and sales tax is 5%. What is the total?

   **A. $\$85.05$** (correct)
   B. $\$94.50$
   C. $\$81.00$
   D. $\$99.45$

   *Why:* Sale price is $90\times0.90=81$. With tax: $81\times1.05=85.05$. Choosing $\$81.00$ leaves out the tax.

5. After a 20% discount, a sweater costs $\$48$. What was the original price?

   A. $\$57.60$
   B. $\$38.40$
   **C. $\$60$** (correct)
   D. $\$68$

   *Why:* The factor is $0.80$, so original $=48\div0.80=60$. Choosing $\$57.60$ adds 20% of 48 to the sale price, which uses the wrong base.

6. A shop pays $\$50$ for a toy and sells it for $\$65$. What is the markup rate on cost?

   A. $23\%$
   B. $15\%$
   C. $130\%$
   **D. $30\%$** (correct)

   *Why:* Markup is $65-50=15$, and $15\div50=0.30$, or 30%. Choosing 23% divides by the selling price instead of the cost.

---

## 4.4 💰 Profit and Loss: Amounts and Percents

*Calculate profit or loss in dollars and as a percent of cost or selling price, and compare deals to decide which is better.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 6.2 Discounts, Markups, and Sales Tax, https://openstax.org/books/contemporary-mathematics/pages/6-2-discounts-markups-and-sales-tax  

**Terms**

- **Cost**: The amount a seller pays to get or make an item.
- **Selling price**: The amount the buyer pays the seller for the item.
- **Profit**: The money gained when the selling price is more than the cost.
- **Loss**: The money lost when the selling price is less than the cost.
- **Base**: The number you divide by when finding a percent, here either the cost or the selling price.
- **Percent profit**: The profit divided by the base, written as a percent.
- **Better deal**: The deal with the greater profit or smaller loss, judged by dollars, by percent, or both.

### Profit and loss amounts

**Cost** is what the seller pays. **Selling price** is what the buyer pays. **Profit** is the gain when you sell for more than you paid.

1. Find the cost and the selling price.
2. Compute $\text{Profit} = \text{Selling price} - \text{Cost}$.
3. If the answer is positive, it is a profit. If it is negative, it is a **loss**, and the loss is the number without the minus sign.

For several items, add all the selling prices, add all the costs, then subtract.

### Profit over several items

A vendor buys 20 scarves at $\$6$ each and sells 15 at $\$10$ each and 5 at $\$4$ each. Find the profit.

1. Total cost: $20 \times 6 = 120$.
2. Total sales: $15 \times 10 + 5 \times 4 = 150 + 20 = 170$.
3. Profit: $170 - 120 = 50$.

Answer: a profit of $\$50$.

### Profit or loss as a percent

A percent needs a **base**, the number you compare with. Divide by the base, then multiply by 100.

1. Find the profit or loss in dollars.
2. Choose the base: cost (the usual choice) or selling price, whichever the problem says.
3. Compute $\dfrac{\text{profit or loss}}{\text{base}} \times 100\%$.
4. State the base in your answer.

If the problem does not say, use cost.

### Percent of cost and of selling price

A shop buys a jacket for $\$40$ and sells it for $\$50$.

1. Profit: $50 - 40 = 10$.
2. Percent of cost: $10 \div 40 = 0.25$, so $25\%$.
3. Percent of selling price: $10 \div 50 = 0.20$, so $20\%$.

On a calculator: 10 ÷ 40 × 100 gives 25.

Answer: $25\%$ of cost, $20\%$ of selling price.

### Comparing deals

To compare deals:

1. Find the profit or loss in dollars for each.
2. Find the percent for each, using the same base.
3. The deal with the larger profit (or smaller loss) is better in dollars. The deal with the larger percent is better per dollar spent.
4. If the two answers differ, say so. A big deal can earn more dollars but a smaller percent.

### Dollars and percents disagree

Deal A: cost $\$200$, sold for $\$250$. Deal B: cost $\$50$, sold for $\$70$.

1. A profit: $250-200=50$. B profit: $70-50=20$.
2. A percent: $50\div200=25\%$. B percent: $20\div50=40\%$.

Answer: A gives more dollars ($\$50$ vs $\$20$). B gives the greater percent ($40\%$ vs $25\%$).

### Selling at a yard sale

You buy a used bike for $\$120$ and sell it for $\$90$. Loss: $90-120=-30$, so a loss of $\$30$. As a percent of cost: $30\div120=25\%$ loss. Knowing this helps you judge whether a resale is worth it.

### Cost base vs selling price base

| Item | Cost base | Selling price base |
|---|---|---|
| Divide profit by | Cost | Selling price |
| Jacket example ($\$10$ profit) | $25\%$ | $20\%$ |
| When used | Default | Only when stated |
| Profit formula | Selling price $-$ cost | Selling price $-$ cost |

### Common mistakes

- Subtracting backward (cost $-$ selling price). Always take selling price first; a negative means loss.
- Dividing by the selling price when the problem wants cost. Check the base.
- Forgetting to add up totals before subtracting when there are many items.
- Choosing the deal with the bigger percent without noting the dollars, or the reverse. Report both.
- Leaving the minus sign on a loss. Say "a loss of $\$30$".

### Key idea

Profit is selling price minus cost, and a negative result is a loss. Percent profit is profit divided by the stated base, usually cost, so always check the base and compare both dollars and percents.

### Summary

- Profit $=$ selling price $-$ cost; negative means loss.
- For many items, total the costs and the sales first.
- Percent $=$ profit or loss $\div$ base $\times 100$.
- Base is cost unless told otherwise.
- Compare deals by dollars and by percent; they can disagree.

### Check your understanding

1. A seller buys 10 mugs at $\$4$ each and sells all 10 for $\$3$ each. What is the result?

   **A. Loss of $\$10$** (correct)
   B. Profit of $\$10$
   C. Loss of $\$1$
   D. Profit of $\$30$

   *Why:* Cost is 40, sales are 30, so 30 - 40 = -10, a loss of $10. Loss of $1 is the loss per mug, not the total.

2. An item costs $\$80$ and sells for $\$100$. What is the profit as a percent of cost?

   A. $20\%$
   **B. $25\%$** (correct)
   C. $80\%$
   D. $125\%$

   *Why:* Profit is 20, and 20 / 80 = 0.25, or 25%. Choosing 20% divides by the selling price instead of the cost.

3. A dealer buys a chair for $\$60$ and sells it for $\$45$. What is the loss as a percent of cost?

   A. $33\%$
   B. $15\%$
   C. $75\%$
   **D. $25\%$** (correct)

   *Why:* Loss is 15, and 15 / 60 = 0.25, or 25%. Choosing 33% divides by the selling price, 45.

4. Deal X: cost $\$100$, sold for $\$130$. Deal Y: cost $\$20$, sold for $\$30$. Which statement is true?

   A. Y has more profit and a greater percent
   **B. X has more profit, Y has a greater percent** (correct)
   C. X has more profit and a greater percent
   D. Y has more profit, X has a greater percent

   *Why:* X earns $30 (30%) and Y earns $10 (50%). X wins in dollars, Y wins in percent.

---

## 4.5 💰 Simple Interest on Loans and Savings

*Use I = Prt to find interest, total amount, principal, rate or time, changing months or days into years first.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 6.3 Simple Interest, https://openstax.org/books/contemporary-mathematics/pages/6-3-simple-interest  
Hand corrections: 2 (18 is not an option; 12.50 = 150 / 12; misconceptions matched to their options)

**Terms**

- **Principal**: The amount of money borrowed or saved at the start, written $P$.
- **Interest**: The money paid for borrowing, or earned for saving, written $I$.
- **Rate**: The percent charged or earned per year, written $r$ and used as a decimal in the formula.
- **Simple interest**: Interest figured only on the original principal, using $I = Prt$.
- **Time in years**: The length of the loan or deposit measured in years, written $t$.
- **Total amount**: The principal plus the interest, $A = P + I$.

### The simple interest formula

**Interest** is money paid for using someone else's money. If you borrow, you pay it. If you save, the bank pays you. The **principal** $P$ is the starting amount. The **rate** $r$ is a yearly percent. The time $t$ is in years.

**Simple interest** uses only the original principal:

$$I = Prt$$

Steps:
1. Change the rate percent to a decimal (divide by 100). For example, $6\% = 0.06$.
2. Make sure time is in years.
3. Multiply $P \times r \times t$.

### Finding interest

You deposit $\$2{,}000$ at $4\%$ simple interest for 3 years. How much interest do you earn?

1. $P = 2000$, $r = 0.04$, $t = 3$.
2. $I = 2000 \times 0.04 \times 3$.
3. $2000 \times 0.04 = 80$, and $80 \times 3 = 240$.

Answer: $\$240$. On the TI-30XS press: 2000 × .04 × 3 ENTER.

### Converting time to years

The rate is per year, so time must be in years.

1. For months, divide by 12. Example: 9 months $= \frac{9}{12} = 0.75$ year.
2. For days, divide by 365. Example: 73 days $= \frac{73}{365} = 0.2$ year.
3. If the problem says to use a 360-day year, divide days by 360 instead.

Weeks work the same way: divide by 52.

### Time in months

You borrow $\$1{,}500$ at $8\%$ for 18 months. Find the interest.

1. $t = \frac{18}{12} = 1.5$ years.
2. $I = 1500 \times 0.08 \times 1.5$.
3. $1500 \times 0.08 = 120$, and $120 \times 1.5 = 180$.

Answer: $\$180$.

### Solving for any unknown

Rearrange $I = Prt$ by dividing both sides by the other letters:

$$P = \frac{I}{rt} \qquad r = \frac{I}{Pt} \qquad t = \frac{I}{Pr}$$

The **total amount** (what you repay or have at the end) is $A = P + I$.

Steps:
1. Write what is known.
2. Pick the form that isolates the unknown.
3. Use decimals for rates and years for time.
4. For a rate, change the decimal answer to a percent (multiply by 100).

### Finding the rate

A $\$600$ loan costs $\$54$ interest over 9 months. Find the yearly rate.

1. $t = \frac{9}{12} = 0.75$.
2. $r = \frac{I}{Pt} = \frac{54}{600 \times 0.75} = \frac{54}{450}$.
3. $\frac{54}{450} = 0.12$.

Answer: $12\%$ per year.

### Finding principal and total

Interest of $\$90$ was earned at $3\%$ for 2 years. Find the principal and the total amount.

1. $P = \frac{90}{0.03 \times 2} = \frac{90}{0.06} = 1500$.
2. $A = P + I = 1500 + 90 = 1590$.

Answer: principal $\$1{,}500$; total $\$1{,}590$.

### A car repair loan

You borrow $\$800$ for a repair at $15\%$ simple interest for 6 months. Time is $0.5$ year. Interest is $800 \times 0.15 \times 0.5 = \$60$. You repay $800 + 60 = \$860$ in all.

### Formulas at a glance

| Find | Formula | Notes |
|---|---|---|
| Interest | $I = Prt$ | Rate as decimal |
| Principal | $P = I/(rt)$ | Divide by $r$ and $t$ |
| Rate | $r = I/(Pt)$ | Change to percent at end |
| Time | $t = I/(Pr)$ | Answer is in years |
| Total | $A = P + I$ | Repay or final balance |
| Months to years | $\text{months}/12$ | Days: $/365$ or $/360$ |

### Common mistakes

- Using $6$ instead of $0.06$ for $6\%$. This makes the interest 100 times too big. Always divide by 100 first.
- Using months as $t$. The rate is yearly, so divide months by 12.
- Stopping at interest when the question asks for the total. Add $P$ to $I$.
- Forgetting to turn a rate answer like $0.12$ into $12\%$.
- Using $360$ days when the problem does not say so. Use $365$ by default.

### Remember

Simple interest is $I = Prt$, with the rate as a decimal and time in years. Rearrange it to find any unknown, and add $P + I$ for the total.

### Recap

- $I = Prt$ gives interest on the original principal only.
- Change percent to a decimal and time to years (months $\div 12$, days $\div 365$ unless told $360$).
- $P = I/(rt)$, $r = I/(Pt)$, $t = I/(Pr)$.
- Total amount is $A = P + I$.
- Change a rate answer back to a percent.

### Check your understanding

1. You save $\$1{,}200$ at $5\%$ simple interest for 2 years. How much interest do you earn?

   **A. $\$120$** (correct)
   B. $\$1{,}320$
   C. $\$60$
   D. $\$12{,}000$

   *Why:* $I = 1200 \times 0.05 \times 2 = 120$. The choice $\$1{,}320$ is the total amount, not the interest.

2. A loan of $\$900$ at $10\%$ lasts 8 months. What is the simple interest?

   **A. $\$60$** (correct)
   B. $\$720$
   C. $\$90$
   D. $\$6$

   *Why:* $t = 8/12 = 2/3$ year. $I = 900 \times 0.10 \times 2/3 = 60$. Using $t=8$ gives $\$720$, which ignores that the rate is yearly.

3. A loan earned $\$150$ interest in 2 years at $6\%$ simple interest. What was the principal?

   **A. $\$1{,}250$** (correct)
   B. $\$1{,}800$
   C. $\$12.50$
   D. $\$125$

   *Why:* $P = 150/(0.06 \times 2) = 150/0.12 = 1250$. Choosing $\$12.50$ comes from dividing 150 by 12, using $6\%$ as 6 instead of 0.06.

4. You borrow $\$500$ and pay $\$40$ interest over 1 year. What is the simple interest rate?

   **A. $8\%$** (correct)
   B. $12.5\%$
   C. $40\%$
   D. $0.8\%$

   *Why:* $r = 40/(500 \times 1) = 0.08 = 8\%$. The $12.5\%$ comes from dividing 500 by 40 upside down.

5. You borrow $\$2{,}000$ at $7\%$ simple interest for 3 years. What total do you repay?

   **A. $\$2{,}420$** (correct)
   B. $\$420$
   C. $\$2{,}140$
   D. $\$2{,}007$

   *Why:* $I = 2000 \times 0.07 \times 3 = 420$, so $A = 2000 + 420 = 2420$. The value $\$420$ is only the interest.

---

## 4.6 💰 Compound and Continuous Interest

*You will be able to find the final amount for yearly, monthly, daily and continuous compounding, use logarithms for doubling time and decay, and compare how compounding frequency changes the result.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 6.4 Compound Interest, https://openstax.org/books/contemporary-mathematics/pages/6-4-compound-interest  
Hand corrections: 1 (TI-30XS: e^x is 2nd + ln)

**Terms**

- **Principal**: The money you start with, written $P$.
- **Compound interest**: Interest that is added to the balance so that it also earns interest later.
- **Compounding periods per year**: The number of times each year interest is added, written $n$.
- **Continuous compounding**: Interest added at every instant, giving $A=Pe^{rt}$.
- **Exponential decay**: A quantity that shrinks by the same fraction in equal times, modeled by $N(t)=N_0e^{-kt}$.
- **Doubling time**: The time needed for a growing amount to become twice as large.
- **Half-life**: The time needed for a decaying amount to fall to half its size.
- **Compounding frequency**: How often interest is added; more often gives a larger amount, up to the continuous limit.

### The compound interest formula

Compound interest means interest is added to your balance, and then that bigger balance earns interest too. Interest earns interest.

The formula is $A=P\left(1+\frac{r}{n}\right)^{nt}$.

- $A$ = final amount
- $P$ = principal (starting money)
- $r$ = yearly rate as a decimal (6% is $0.06$)
- $n$ = compoundings per year
- $t$ = years

Values of $n$: yearly 1, quarterly 4, monthly 12, daily 365.

Steps:
1. Change the rate to a decimal.
2. Find $r/n$ and add 1.
3. Find $nt$.
4. Raise the number from step 2 to the power $nt$ using the $y^x$ (or ^) key.
5. Multiply by $P$.

On the TI-30XS, type the bracket first: $P\times(1+r\div n)\ \wedge\ (n\times t)$ then press enter. Keep the brackets around the exponent. Do not round until the end.

### Monthly compounding

Invest $\$5000$ at 6% compounded monthly for 3 years.

1. $r=0.06$, $n=12$, $t=3$, so $r/n=0.005$ and $nt=36$.
2. $A=5000(1.005)^{36}$.
3. Keys: 5000 × ( 1 + 0.06 ÷ 12 ) ^ ( 12 × 3 ) enter.
4. $(1.005)^{36}\approx1.19668$.
5. $A\approx5000\times1.19668=\$5983.40$.

Answer: about $\$5983.40$. The interest earned is about $\$983.40$.

### Continuous compounding, growth and decay

Continuous compounding means interest is added at every instant. The formula is $A=Pe^{rt}$, where $e\approx2.71828$ is a special constant. On the TI-30XS, press 2nd then ln (the $e^x$ key is printed above ln), type $rt$, close the bracket, and multiply by $P$.

Decay uses a negative exponent: $N(t)=N_0e^{-kt}$, where $k>0$ is the decay rate.

To find a time, use the natural logarithm $\ln$, which undoes $e^x$: $\ln(e^x)=x$.

Doubling time at rate $r$: set $2P=Pe^{rt}$, so $2=e^{rt}$ and $t=\frac{\ln 2}{r}$.

Half-life: set $\frac12N_0=N_0e^{-kt}$, so $t=\frac{\ln 2}{k}$.

Steps for any time problem:
1. Divide both sides by the starting amount.
2. Take $\ln$ of both sides.
3. Divide by the rate.

### Continuous interest and doubling time

a) Find $A$ if $\$2000$ earns 4% compounded continuously for 5 years.

1. $rt=0.04\times5=0.2$.
2. $A=2000e^{0.2}$.
3. $e^{0.2}\approx1.2214$.
4. $A\approx\$2442.81$.

b) How long to double at 4% continuous?

1. $t=\ln2/0.04$.
2. Keys: ln 2 ÷ 0.04 enter, giving $0.6931\div0.04\approx17.33$.

Answer: about $\$2442.81$, and about 17.3 years.

### Half-life

A substance decays by $N(t)=80e^{-0.05t}$ (grams, $t$ in days). When is 40 grams left?

1. $40=80e^{-0.05t}$, so $0.5=e^{-0.05t}$.
2. $\ln0.5=-0.05t$.
3. $\ln0.5\approx-0.6931$, so $t=\frac{-0.6931}{-0.05}\approx13.86$.

Answer: about 13.9 days.

### Comparing compounding frequency

With the same $P$, $r$ and $t$, more compounding periods give a larger amount. But the gain gets smaller each time. Continuous compounding is the limit: no schedule can beat $Pe^{rt}$.

To compare, compute $A$ for each $n$ with the same $P$, $r$ and $t$, then rank the results.

### Same deposit, four schedules

$\$1000$ at 8% for 1 year.

- Yearly: $1000(1.08)^1=\$1080.00$
- Monthly: $1000(1+0.08/12)^{12}\approx\$1083.00$
- Daily: $1000(1+0.08/365)^{365}\approx\$1083.28$
- Continuous: $1000e^{0.08}\approx\$1083.29$

The jump from yearly to monthly is $\$3.00$, but daily to continuous is only about one cent. The amounts rise but level off.

### Choosing a savings account

Two banks offer 5% on $\$10{,}000$ for 10 years. Bank A compounds yearly: $10000(1.05)^{10}\approx\$16{,}288.95$. Bank B compounds daily: $10000(1+0.05/365)^{3650}\approx\$16{,}486.65$. Bank B pays about $\$197.70$ more for the same rate, so it is the better choice.

### Formulas side by side

| Situation | Formula | Key point |
|---|---|---|
| Compounded $n$ times a year | $A=P(1+r/n)^{nt}$ | $n$=1, 4, 12, 365 |
| Continuous | $A=Pe^{rt}$ | Upper limit for any $n$ |
| Decay | $N=N_0e^{-kt}$ | Negative exponent |
| Doubling time | $t=\ln2/r$ | Uses $\ln$ |
| Half-life | $t=\ln2/k$ | Uses $\ln$ |

### Common mistakes

- Using 6 instead of 0.06 for the rate. Always convert percent to decimal first.
- Leaving out brackets around $nt$ on the calculator, so only $n$ is the power. Use ( ) around the whole exponent.
- Rounding $1+r/n$ early. Rounding too soon changes the answer; keep all digits.
- Using $r$ instead of $r/n$ inside the bracket. The rate must be split over the periods.
- Taking $\ln$ before dividing by $P$ when solving for time. Divide first.
- Forgetting that $A$ includes the principal. Interest is $A-P$.

### Remember

Compound interest is $A=P(1+r/n)^{nt}$ and continuous is $A=Pe^{rt}$. More compounding gives more money, but never more than the continuous amount.

### Recap

- Compound interest earns interest on interest.
- $A=P(1+r/n)^{nt}$; use ^ with brackets and a decimal rate.
- Continuous: $A=Pe^{rt}$, using the $e^x$ key.
- Decay: $N=N_0e^{-kt}$.
- Use $\ln$ to solve for time: doubling $t=\ln2/r$, half-life $t=\ln2/k$.
- More compounding periods raise the amount, with smaller gains each time, up to the continuous limit.

### Check your understanding

1. $\$2000$ is invested at 5% compounded quarterly for 2 years. Which expression gives the final amount?

   **A. $2000(1+0.0125)^{8}$** (correct)
   B. $2000(1+0.05)^{8}$
   C. $2000(1+0.0125)^{2}$
   D. $2000(1+0.05\times8)$

   *Why:* Quarterly means $n=4$, so $r/n=0.0125$ and $nt=8$. Using $0.05$ inside the bracket forgets to divide the rate by $n$.

2. $\$1000$ earns 6% compounded monthly for 1 year. What is the amount, to the nearest cent?

   **A. $\$1061.68$** (correct)
   B. $\$1060.00$
   C. $\$1072.00$
   D. $\$1061.36$

   *Why:* $A=1000(1.005)^{12}\approx1061.68$. $\$1060.00$ is yearly compounding, which ignores the extra interest on interest.

3. $\$3000$ earns 4% compounded continuously for 10 years. What is the amount, to the nearest dollar?

   **A. $\$4475$** (correct)
   B. $\$4441$
   C. $\$4200$
   D. $\$1209$

   *Why:* $A=3000e^{0.4}\approx3000\times1.4918=4475$. $\$4441$ is yearly compounding, which is smaller than continuous.

4. A substance decays by $N=N_0e^{-0.1t}$. Which expression gives its half-life?

   **A. $\ln2\div0.1$** (correct)
   B. $2\div0.1$
   C. $0.1\div\ln2$
   D. $e^{0.1}\div2$

   *Why:* Setting $0.5=e^{-0.1t}$ and taking $\ln$ gives $t=\ln2/0.1\approx6.93$. Dividing 2 by 0.1 skips the logarithm.

5. The same sum earns 5% for 10 years under four schedules. Which gives the largest amount?

   **A. Continuous compounding** (correct)
   B. Daily compounding
   C. Monthly compounding
   D. Yearly compounding

   *Why:* More compounding gives more money, and continuous is the limit that no finite schedule exceeds. Daily is tempting but is slightly smaller.

6. $\$1000$ at 8% for 1 year is compounded yearly, then monthly. About how much more does monthly give?

   **A. $\$3.00$** (correct)
   B. $\$0.30$
   C. $\$30.00$
   D. $\$83.00$

   *Why:* Yearly gives $1080.00$; monthly gives about $1083.00$, a difference of about $\$3.00$. The gain is small, not $\$30$.

---

## 4.7 🏦 Effective Annual Rate, APR, and Comparing Offers

*Convert a nominal rate with any compounding into an effective annual rate, explain what APR reports, and pick the better loan or savings offer.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 6.4 Compound Interest, https://openstax.org/books/contemporary-mathematics/pages/6-4-compound-interest  

**Terms**

- **Nominal rate**: The yearly interest rate as stated, before the effect of compounding is counted.
- **Compounding periods per year (n)**: The number of times per year that interest is added to the balance.
- **Effective annual rate (EAR)**: The single yearly rate that gives the same growth as the nominal rate compounded n times a year.
- **Continuous compounding**: The limit of compounding more and more often, which gives growth factor $e^r$ in one year.
- **APR**: The annual percentage rate, a yearly borrowing cost stated by the lender as a nominal rate.
- **Yield**: The actual percent a savings account earns in one year, which is the effective rate.

### Effective annual rate

A **nominal rate** is the rate a bank states, such as 6% per year. If interest is added more than once a year, you earn interest on interest, so you really earn a bit more than 6%.

The **effective annual rate (EAR)** is the true yearly growth rate. With nominal rate $r$ (as a decimal) and $n$ compounding periods a year:

$$\text{EAR}=\left(1+\frac{r}{n}\right)^n-1$$

Steps:
1. Change the percent to a decimal.
2. Divide $r$ by $n$.
3. Add 1, then raise to the power $n$.
4. Subtract 1 and write as a percent.

For **continuous compounding**, use $\text{EAR}=e^r-1$.

### Monthly compounding

Find the EAR for 6% compounded monthly.

1. $r=0.06$, $n=12$, so $r/n=0.005$.
2. $(1.005)^{12}\approx 1.06168$.
3. Subtract 1: $0.06168$.

Answer: about $6.17\%$.

Calculator: press 1.005, then the $x^y$ key (^), 12, Enter, then subtract 1.

### Continuous compounding

Find the EAR for 5% compounded continuously.

1. $r=0.05$.
2. $e^{0.05}\approx1.05127$.
3. Subtract 1: $0.05127$.

Answer: about $5.13\%$.

Calculator: press 2nd, then $e^x$, then 0.05, Enter, then subtract 1.

### What APR reports

The **APR** (annual percentage rate) is the yearly cost of borrowing, stated as a rate by the lender. For a loan with interest added monthly, the APR is usually the monthly rate times 12. That makes it a nominal rate.

Because it does not include compounding, the effective rate is higher whenever compounding is more often than yearly. A credit card with 18% APR compounded monthly has a monthly rate of $0.18/12=0.015$. Its EAR is $(1.015)^{12}-1\approx19.56\%$.

### From APR to effective rate

A card has a 24% APR with interest added monthly. What is the real yearly rate?

1. Monthly rate: $0.24/12=0.02$.
2. $(1.02)^{12}\approx1.26824$.
3. Subtract 1: $0.26824$.

Answer: about $26.82\%$, higher than the stated 24%.

### Comparing offers

Offers can use different compounding, so compare them on the same basis.

1. Convert each offer to its effective annual rate.
2. For savings, choose the **higher** effective rate (yield).
3. For loans, choose the **lower** effective rate.

A higher nominal rate does not always win. Compounding can change the order when rates are close.

### Which savings account?

Bank A pays 4.00% compounded daily. Bank B pays 4.05% compounded yearly. Which is better?

1. A: $(1+0.04/365)^{365}-1\approx0.04081$, or $4.08\%$.
2. B: the EAR is just $4.05\%$.
3. $4.08\%>4.05\%$.

Answer: Bank A is better, even though its stated rate is lower.

### Choosing a loan

You are offered a loan at 9.0% compounded monthly and another at 9.1% compounded yearly. The first has EAR $(1.0075)^{12}-1\approx9.38\%$. The second is $9.10\%$. The second loan costs less per year, so choose it even though 9.1 is the bigger number.

### Rates side by side

| Rate | What it is | Includes compounding? |
|---|---|---|
| Nominal rate | Stated yearly rate | No |
| APR | Lender's stated yearly borrowing rate | Usually no |
| EAR / yield | True yearly growth rate | Yes |
| Formula | $(1+r/n)^n-1$ | Continuous: $e^r-1$ |

### Common mistakes

- Comparing nominal rates directly. Different compounding makes them unfair to compare. Convert to EAR first.
- Forgetting to subtract 1. $(1.005)^{12}=1.0617$ is a growth factor, not a rate.
- Not dividing $r$ by $n$. Use $r/n$ inside the parentheses.
- Choosing the higher rate for a loan. Borrowers want the lower effective rate.
- Entering 6 instead of 0.06. Always change the percent to a decimal.

### Key idea

The effective annual rate shows the true yearly growth after compounding, so it is the fair way to compare offers. Higher is better for savings, and lower is better for loans.

### Summary

- EAR $=(1+r/n)^n-1$; continuous: $e^r-1$.
- Compounding more often makes the EAR larger than the nominal rate.
- APR is a stated nominal yearly borrowing rate and usually does not include compounding.
- Convert offers to EAR before comparing.
- Savings: pick the higher yield. Loans: pick the lower rate.

### Check your understanding

1. What is the effective annual rate for 8% compounded quarterly?

   **A. $8.24\%$** (correct)
   B. $8.00\%$
   C. $2.00\%$
   D. $8.30\%$

   *Why:* Quarterly rate is 0.02, so $(1.02)^4-1\approx0.0824$, or 8.24%. Choosing 8% ignores compounding.

2. Which expression gives the effective annual rate for 5% compounded continuously?

   **A. $e^{0.05}-1$** (correct)
   B. $(1.05)^{12}-1$
   C. $e^{5}-1$
   D. $0.05e-1$

   *Why:* Continuous compounding uses $e^r-1$ with $r=0.05$. Using $e^5$ forgets to change 5% to a decimal.

3. A card has 12% APR with interest added monthly. Its effective annual rate is closest to which value?

   **A. $12.68\%$** (correct)
   B. $12.00\%$
   C. $1.00\%$
   D. $13.50\%$

   *Why:* Monthly rate is 0.01, so $(1.01)^{12}-1\approx0.1268$. The APR is stated without counting interest on interest, so 12% is too low.

4. Savings A pays 3.0% compounded monthly. Savings B pays 3.02% compounded yearly. Which has the higher yield?

   **A. A, about 3.04%** (correct)
   B. B, because 3.02 is larger than 3.0
   C. They are equal
   D. B, about 3.04%

   *Why:* A has EAR $(1.0025)^{12}-1\approx3.04\%$, which beats B's 3.02%. Choosing B compares nominal rates only.

5. Loan X is 6% compounded monthly (EAR 6.17%). Loan Y is 6.1% compounded yearly. Which should a borrower choose?

   **A. Loan Y, because 6.10% is lower than 6.17%** (correct)
   B. Loan X, because 6% is lower than 6.1%
   C. Loan X, because it is compounded more often
   D. Loan Y, because yearly is always worse

   *Why:* Borrowers want the lower effective rate, and Y at 6.10% is lower than X at 6.17%. Choosing X compares the nominal rates only.

---

## 4.8 💰 Present and Future Value of Money

*Find what a deposit grows to, how much to deposit now to reach a goal, and how long or what rate is needed.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 6.4 Compound Interest, https://openstax.org/books/contemporary-mathematics/pages/6-4-compound-interest; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 6.6 Methods of Savings, https://openstax.org/books/contemporary-mathematics/pages/6-6-methods-of-savings  

**Terms**

- **Principal**: The amount of money you deposit or borrow at the start, also called present value.
- **Future value**: The amount a deposit grows to after interest has been added for some time.
- **Compounding periods per year**: The number of times per year interest is added to the balance, written as $n$.
- **Present value**: The amount you must deposit now to reach a chosen future amount.
- **Logarithm**: The tool that brings a variable out of an exponent so you can solve for time.
- **Doubling time**: The time it takes for money to grow to twice its starting amount.

### Future value: how much will it grow to?

The **principal** $P$ is the money you start with. The **future value** $A$ is what it becomes later. The rate $r$ is written as a decimal (5% is $0.05$) and $t$ is time in years.

Choose the formula by how interest is paid:
1. Simple interest (paid only on the starting amount): $A = P(1 + rt)$
2. Compound interest ($n$ times per year): $A = P\left(1+\frac{r}{n}\right)^{nt}$
3. Continuous compounding: $A = Pe^{rt}$

Common values of $n$: yearly 1, semiannual 2, quarterly 4, monthly 12, daily 365.

### Future value with monthly compounding

Deposit $\$3000$ at 6% compounded monthly for 5 years.
1. $P=3000$, $r=0.06$, $n=12$, $t=5$.
2. $A = 3000(1+0.06/12)^{60} = 3000(1.005)^{60}$.
3. $(1.005)^{60}\approx 1.34885$.
4. $A \approx 3000 \times 1.34885 = 4046.55$.
Calculator: 3000 × ( 1.005 ) ^ 60 enter.
Answer: about $\$4046.55$.

### Present value: how much to put in now?

**Present value** is the deposit needed today to reach a goal. Start with the future value formula and divide to get $P$ alone.
1. Compound: $P = \dfrac{A}{\left(1+\frac{r}{n}\right)^{nt}}$
2. Simple: $P = \dfrac{A}{1+rt}$
3. Continuous: $P = Ae^{-rt}$

The present value is always less than the goal when the rate is positive.

### Saving for a goal

You want $\$10000$ in 8 years. The account pays 4% compounded quarterly.
1. $A=10000$, $r=0.04$, $n=4$, $t=8$, so $nt=32$.
2. $P = 10000/(1.01)^{32}$.
3. $(1.01)^{32}\approx 1.3749$.
4. $P \approx 10000/1.3749 \approx 7273$.
Calculator: 10000 ÷ ( 1.01 ) ^ 32 enter.
Answer: about $\$7273$.

### Solving for time or rate

To find **time**, isolate the power, then take a logarithm.
1. Divide both sides by $P$ to get $(1+r/n)^{nt}=A/P$.
2. Take the log of both sides: $nt\,\ln(1+r/n)=\ln(A/P)$.
3. Divide: $t=\dfrac{\ln(A/P)}{n\ln(1+r/n)}$.

For continuous growth: $t=\dfrac{\ln(A/P)}{r}$.

To find **rate**, isolate the power and take a root:
1. $(1+r/n)^{nt}=A/P$.
2. $1+r/n=(A/P)^{1/(nt)}$.
3. $r = n\left[(A/P)^{1/(nt)}-1\right]$.

**Doubling time** means $A/P=2$, so use $\ln 2\approx0.693$.

### Time to double and rate needed

Time: how long for money to double at 5% compounded yearly?
1. $(1.05)^t=2$.
2. $t=\ln 2/\ln 1.05 = 0.6931/0.04879\approx 14.2$ years.
Calculator: ln(2) ÷ ln(1.05) enter.

Rate: $\$2000$ grows to $\$2800$ in 6 years, compounded yearly.
1. $(1+r)^6=1.4$.
2. $1+r=1.4^{1/6}\approx1.0577$.
3. $r\approx0.0577$, about 5.77%.
Calculator: 1.4 ^ ( 1 ÷ 6 ) enter.

### Planning a car purchase

You want $\$6000$ for a down payment in 3 years. A savings account pays 3% compounded monthly. Then $P=6000/(1.0025)^{36}$. Since $(1.0025)^{36}\approx1.0941$, $P\approx\$5484$. Depositing about $\$5484$ today reaches your goal.

### Formulas side by side

| Type | Future value | Present value | Solve for time |
|---|---|---|---|
| Simple | $P(1+rt)$ | $A/(1+rt)$ | $t=(A/P-1)/r$ |
| Compound | $P(1+r/n)^{nt}$ | $A/(1+r/n)^{nt}$ | $\ln(A/P)/[n\ln(1+r/n)]$ |
| Continuous | $Pe^{rt}$ | $Ae^{-rt}$ | $\ln(A/P)/r$ |

### Common mistakes

- Using $r=5$ instead of $0.05$. Always change the percent to a decimal.
- Forgetting to divide the rate by $n$ or to multiply $t$ by $n$. Rate per period is $r/n$ and periods are $nt$.
- Multiplying by the growth factor to find present value. Divide instead.
- Taking the log of only part of the equation. Isolate the power first.
- Pressing $\ln 2/\ln 1+r$ without brackets. Use $\ln(1.05)$ as one step.
- Rounding the growth factor too early. Keep all digits on the calculator.

### Remember

Future value multiplies by a growth factor; present value divides by the same factor. To find time use logs, and to find rate use a root, after isolating the power.

### Recap

- Simple: $A=P(1+rt)$; compound: $A=P(1+r/n)^{nt}$; continuous: $A=Pe^{rt}$.
- Present value: divide the goal by the growth factor.
- Time: isolate the power, then use logs.
- Rate: isolate the power, then take the $nt$-th root and subtract 1.
- Doubling time uses $A/P=2$.

### Check your understanding

1. You deposit $\$2000$ at 4% compounded quarterly for 3 years. Which expression gives the future value?

   **A. $2000(1.01)^{12}$** (correct)
   B. $2000(1.04)^{12}$
   C. $2000(1.01)^{3}$
   D. $2000(1.04)^{3}$

   *Why:* Quarterly means $n=4$, so rate per period is $0.04/4=0.01$ and periods are $4\times3=12$. Using 1.04 forgets to divide the rate by 4.

2. $\$500$ earns 6% simple interest for 4 years. What is the future value?

   **A. $\$620$** (correct)
   B. $\$120$
   C. $\$631$
   D. $\$524$

   *Why:* $A=500(1+0.06\cdot4)=500(1.24)=620$. The 120 is only the interest, not the total amount.

3. How much must you deposit now at 5% compounded yearly to have $\$5000$ in 2 years?

   **A. $\$4535$** (correct)
   B. $\$4500$
   C. $\$5512$
   D. $\$4762$

   *Why:* $P=5000/(1.05)^2=5000/1.1025\approx4535$. Choosing 4762 uses only one year of discounting.

4. A goal of $\$8000$ in 5 years, with continuous compounding at 3%. Which gives the deposit?

   **A. $8000e^{-0.15}$** (correct)
   B. $8000e^{0.15}$
   C. $8000/(1.03)^{5}$
   D. $8000e^{-3\cdot5}$

   *Why:* Continuous present value is $P=Ae^{-rt}$ with $rt=0.15$. Using $e^{0.15}$ would give a future value instead.

5. About how many years for money to double at 7% compounded yearly?

   **A. $10.2$** (correct)
   B. $14.3$
   C. $7.0$
   D. $0.1$

   *Why:* $t=\ln2/\ln1.07=0.6931/0.06766\approx10.2$. Dividing 100 by 7 gives about 14.3, which is not the exact answer.

6. $\$1000$ grows to $\$1500$ in 5 years, compounded yearly. What is the yearly rate?

   **A. $8.4\%$** (correct)
   B. $10\%$
   C. $50\%$
   D. $7.5\%$

   *Why:* $(1+r)^5=1.5$, so $1+r=1.5^{1/5}\approx1.0845$ and $r\approx8.4\%$. Choosing 10% divides the 50% growth by 5 and ignores compounding.

---

## 5.1 📐 Parallel and Perpendicular Lines: Angles and Slopes

*Find missing angles using straight lines, right angles and transversals, decide if lines are parallel or perpendicular, and use slopes to compare lines.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 10.1 Points, Lines, and Planes, https://openstax.org/books/contemporary-mathematics/pages/10-1-points-lines-and-planes; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 10.2 Angles, https://openstax.org/books/contemporary-mathematics/pages/10-2-angles; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 5.5 Graphing Linear Equations and Inequalities, https://openstax.org/books/contemporary-mathematics/pages/5-5-graphing-linear-equations-and-inequalities  
Hand corrections: 3 (explanation contradicted itself; the stated reason gives 27.5, not 30; misconceptions matched to their options)

**Terms**

- **complementary angles**: Two angles whose measures add to $90^\circ$.
- **supplementary angles**: Two angles whose measures add to $180^\circ$.
- **vertical angles**: The equal angles that sit opposite each other when two lines cross.
- **perpendicular lines**: Lines that cross at a $90^\circ$ angle.
- **transversal**: A line that crosses two or more other lines.
- **corresponding angles**: Angles in the same position at each crossing of a transversal; equal when the lines are parallel.
- **alternate interior angles**: Angles between the two lines on opposite sides of the transversal; equal when the lines are parallel.
- **same-side interior angles**: Angles between the two lines on the same side of the transversal; they add to $180^\circ$ when the lines are parallel.
- **parallel lines**: Lines in the same plane that never meet and point in the same direction.
- **slope**: How steep a line is: rise divided by run, $m=\frac{y_2-y_1}{x_2-x_1}$.
- **negative reciprocal**: The number you get by flipping a fraction and changing its sign, such as $\frac{2}{3}$ and $-\frac{3}{2}$.

### Complementary and supplementary angles

Angles are measured in degrees. **Complementary** angles add to $90^\circ$. **Supplementary** angles add to $180^\circ$.

A straight line is $180^\circ$. So angles that sit side by side on a straight line are supplementary. A square corner is $90^\circ$, so two angles that fill it are complementary.

To find a missing angle:
1. Decide if the total is $90^\circ$ or $180^\circ$.
2. Subtract the known angle from that total.

When two lines cross, they make four angles. Angles opposite each other are **vertical angles**, and they are equal. Angles next to each other are supplementary.

### Missing angle on a line

Two lines cross. One angle is $50^\circ$. Find its neighbor and its opposite angle.

1. The neighbor is on a straight line with it, so it is supplementary: $180-50=130$.
2. The opposite angle is a vertical angle, so it equals $50^\circ$.

Answer: the neighbor is $130^\circ$ and the opposite angle is $50^\circ$.

### Perpendicular lines and right angles

**Perpendicular** lines cross at $90^\circ$. All four angles at the crossing are right angles. A small square drawn in the corner marks a right angle.

If you know one angle at the crossing is $90^\circ$, all four are $90^\circ$. Conversely, if any one angle between two crossing lines is $90^\circ$, the lines are perpendicular.

If a right angle is split into two parts, the parts are complementary. Subtract the known part from $90^\circ$.

### Angle inside a right angle

A wall meets the floor at a right angle. A brace splits that corner. One part is $(2x+10)^\circ$ and the other is $40^\circ$. Find $x$.

1. Parts add to $90$: $2x+10+40=90$.
2. $2x+50=90$, so $2x=40$.
3. $x=20$.

Answer: $x=20$, and the first part is $50^\circ$.

### Angles formed by a transversal

A **transversal** is a line crossing two other lines. If those two lines are parallel, the eight angles fall into just two sizes: one size and its supplement.

Equal pairs:
- **Corresponding** angles (same position at each crossing).
- **Alternate interior** angles (between the lines, opposite sides).
- **Alternate exterior** angles (outside the lines, opposite sides).

Supplementary pair:
- **Same-side interior** angles add to $180^\circ$.

Method: name the pair type, then use equal or $180^\circ$. Vertical angles and straight lines also still work.

### Using a transversal

Lines $a \parallel b$ are cut by a transversal. An angle at line $a$ is $65^\circ$. Find (1) its alternate interior partner at $b$ and (2) the same-side interior angle at $b$.

1. Alternate interior angles are equal, so the partner is $65^\circ$.
2. The same-side interior angle is supplementary to the $65^\circ$ angle: $180-65=115$.

Answer: $65^\circ$ and $115^\circ$.

### Deciding parallel lines from angles

The rules also work backward. Two lines are parallel if a transversal makes:
- equal corresponding angles, or
- equal alternate interior (or alternate exterior) angles, or
- same-side interior angles that add to $180^\circ$.

Steps: find the pair type, compare the measures, and decide. If the angles do not match, the lines are not parallel. This works for streets cut by a cross street or for a picture frame's sides.

### Are the streets parallel?

Cross street $C$ meets Oak Street making a $72^\circ$ angle on the north-east side, and meets Pine Street making a $75^\circ$ angle in the same position.

1. These are corresponding angles.
2. $72\ne 75$.

Answer: Oak and Pine are not parallel. They would be parallel only if both angles were equal.

### Slopes of parallel and perpendicular lines

**Slope** measures steepness: $m=\frac{y_2-y_1}{x_2-x_1}$.

- **Parallel** lines have equal slopes: $m_1=m_2$.
- **Perpendicular** lines have slopes whose product is $-1$: $m_1\cdot m_2=-1$.

To get a perpendicular slope, flip the fraction and change the sign (the **negative reciprocal**). The slope $\frac{2}{3}$ becomes $-\frac{3}{2}$. The slope $4$ becomes $-\frac14$.

For an equation like $y=mx+b$, the slope is the number in front of $x$.

### Slope of a perpendicular line

Line $L$ passes through $(1,2)$ and $(5,10)$. Find the slope of a line perpendicular to $L$.

1. Slope of $L$: $\frac{10-2}{5-1}=\frac84=2$.
2. Negative reciprocal: $-\frac12$.
3. Check: $2\cdot\left(-\frac12\right)=-1$.

Answer: $-\frac12$. On the TI-30XS, press 8 ÷ 4 ENTER to get 2.

### Hanging a shelf

A carpenter wants a shelf bracket to meet a wall at $90^\circ$. The brace makes a $35^\circ$ angle with the shelf and splits the wall corner. The other part of the corner is $90-35=55^\circ$. Knowing that right angles split into complementary parts lets her check the fit without a special tool.

### Angle and slope rules

| Situation | Rule |
|---|---|
| Complementary | sum $=90^\circ$ |
| Supplementary / straight line | sum $=180^\circ$ |
| Vertical angles | equal |
| Corresponding (parallel lines) | equal |
| Alternate interior/exterior | equal |
| Same-side interior | sum $=180^\circ$ |
| Parallel slopes | $m_1=m_2$ |
| Perpendicular slopes | $m_1m_2=-1$ |

### Common mistakes

- Using $90$ when the angles are on a straight line. Straight lines total $180$.
- Saying same-side interior angles are equal. They are supplementary.
- Applying transversal rules when the lines are not known to be parallel. The equal pairs only hold for parallel lines.
- Using only the flip for a perpendicular slope. You must also change the sign: $\frac23$ becomes $-\frac32$, not $\frac32$.
- Thinking slopes $2$ and $-2$ are perpendicular. Their product is $-4$.

### Key idea

Angles on a line total $180^\circ$, in a right angle total $90^\circ$, and a transversal across parallel lines makes equal pairs or supplementary pairs. Parallel lines share a slope, and perpendicular slopes multiply to $-1$.

### Summary

- Complementary: $90^\circ$. Supplementary: $180^\circ$. Vertical angles are equal.
- Perpendicular lines make four $90^\circ$ angles.
- With parallel lines: corresponding and alternate angles are equal; same-side interior angles add to $180^\circ$.
- Equal corresponding or alternate angles show the lines are parallel.
- Parallel slopes are equal; perpendicular slopes are negative reciprocals.

### Check your understanding

1. Two angles lie side by side on a straight line. One is $118^\circ$. What is the other?

   **A. $62^\circ$** (correct)
   B. $72^\circ$
   C. $118^\circ$
   D. $242^\circ$

   *Why:* Angles on a straight line total 180, so 180 - 118 = 62. Choosing 72 comes from subtracting from 190 instead of 180.

2. A right angle is split into two parts. One part is $(3x)^\circ$ and the other is $36^\circ$. What is $x$?

   **A. $18$** (correct)
   B. $42$
   C. $54$
   D. $12$

   *Why:* The parts add to 90: 3x + 36 = 90, so 3x = 54 and x = 18. The value 54 is the angle 3x, not x.

3. Parallel lines are cut by a transversal. One interior angle is $110^\circ$. What is the same-side interior angle on the other line?

   **A. $70^\circ$** (correct)
   B. $110^\circ$
   C. $90^\circ$
   D. $250^\circ$

   *Why:* Same-side interior angles are supplementary, so 180 - 110 = 70. Choosing 110 treats them as equal, which is true only for alternate interior angles.

4. A transversal crosses two lines. Alternate interior angles are $(4x+5)^\circ$ and $65^\circ$. For what $x$ are the lines parallel?

   **A. $15$** (correct)
   B. $17.5$
   C. $30$
   D. $12.5$

   *Why:* Parallel lines need equal alternate interior angles: 4x + 5 = 65, so 4x = 60 and x = 15. Choosing 30 comes from dividing 60 by 2 instead of 4.

5. A line has slope $\frac{2}{5}$. What is the slope of a line perpendicular to it?

   **A. $-\frac{5}{2}$** (correct)
   B. $\frac{5}{2}$
   C. $-\frac{2}{5}$
   D. $\frac{2}{5}$

   *Why:* Flip the fraction and change the sign: -5/2. Check: (2/5)(-5/2) = -1. Choosing 5/2 forgets the sign change.

6. Line $A$ is $y=3x+1$. Line $B$ passes through $(0,4)$ and $(3,3)$. How are the lines related?

   **A. Perpendicular** (correct)
   B. Parallel
   C. Neither
   D. The same line

   *Why:* Slope of A is 3. Slope of B is (3-4)/(3-0) = -1/3. The product is 3 times -1/3 = -1, so they are perpendicular. Calling them parallel mistakes different slopes for equal ones.

---

## 5.2 📐 Perimeter and Area of Polygons

*You will be able to find the perimeter and area of triangles, rectangles, squares, parallelograms and trapezoids, combine shapes, and solve for a missing side.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 10.4 Polygons, Perimeter, and Circumference, https://openstax.org/books/contemporary-mathematics/pages/10-4-polygons-perimeter-and-circumference; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 10.6 Area, https://openstax.org/books/contemporary-mathematics/pages/10-6-area  
Hand corrections: 4 (legs of 6 and 7 cannot fit bases 10 and 16 at height 5; matches the corrected legs; matches the corrected legs; with height 5 the second leg must be about 6.4 m)

**Terms**

- **Perimeter**: The total distance around the outside of a shape, found by adding all its side lengths.
- **Area**: The amount of flat space inside a shape, measured in square units.
- **Height**: The straight-line distance from the base to the opposite side, measured at a right angle to the base.
- **Parallelogram**: A four-sided shape whose opposite sides are parallel and equal in length.
- **Triangle area**: Half of the base times the matching perpendicular height.
- **Trapezoid**: A four-sided shape with one pair of parallel sides, called the bases.
- **Composite shape**: A figure made of several simpler shapes joined together.
- **Unknown side**: A side length that is not given and is found by solving an equation from the area or perimeter formula.

### Perimeter: the distance around

**Perimeter** is the total distance around a shape. Think of walking along a fence all the way around.

1. List every side length.
2. Add them all.
3. Write the length unit (feet, meters).

Rectangle: $P = 2l + 2w$. Square with side $s$: $P = 4s$. Triangle, parallelogram and trapezoid: just add all sides. In a parallelogram, opposite sides are equal, so $P = 2a + 2b$. Use the slanted sides, not the height.

### Fencing a yard

A yard is a rectangle 30 ft by 18 ft. Fence costs $\$4$ per foot. How much fence, and what cost?

1. $P = 2(30) + 2(18) = 60 + 36 = 96$ ft.
2. Cost $= 96 \times 4 = 384$.

Answer: 96 ft of fence, costing $\$384$.

### Area of rectangles, squares, parallelograms

**Area** is the space inside a shape. It is measured in square units, such as $\text{ft}^2$.

Rectangle: $A = l \times w$. Square: $A = s^2$. Parallelogram: $A = b \times h$.

The **height** $h$ must be perpendicular (at a right angle) to the base. For a parallelogram it is NOT the slanted side. Imagine cutting off a triangle from one end and moving it to the other end: you get a rectangle with the same base and height.

### Parallelogram area

A parallelogram has base 12 cm, slanted side 7 cm, and perpendicular height 6 cm. Find its area.

1. Use $A = b h$.
2. $A = 12 \times 6 = 72$.

Answer: $72\ \text{cm}^2$. The 7 cm is not used.

### Area of a triangle

A triangle is half of a parallelogram with the same base and height. So $A = \frac{1}{2} b h$.

1. Pick any side as the base.
2. Use the height that goes from the opposite corner straight to that base, at a right angle.
3. Multiply, then take half.

Any base works if you pair it with its own height. The answer is the same.

### Triangle area

A triangle has base 14 m and height 9 m. Find the area.

1. $A = \frac{1}{2}(14)(9)$.
2. $14 \times 9 = 126$, half is 63.

Answer: $63\ \text{m}^2$. Calculator: 14 × 9 ÷ 2 ENTER.

### Area of a trapezoid

A **trapezoid** has one pair of parallel sides, called bases, $b_1$ and $b_2$. The height is the perpendicular distance between them.

$$A = \frac{1}{2}(b_1 + b_2)h$$

Steps: 1. Find the two parallel sides. 2. Add them. 3. Multiply by the height. 4. Halve. The two slanted legs are not used for area (they are used for perimeter).

### Trapezoid area

A trapezoid has parallel sides 10 ft and 16 ft, height 5 ft, and two equal legs of about 5.8 ft each. Find area and perimeter.

1. $A = \frac{1}{2}(10+16)(5) = \frac{1}{2}(26)(5) = 65$ ft².
2. $P = 10 + 16 + 5.8 + 5.8 = 37.6$ ft.

Answer: area $65\ \text{ft}^2$, perimeter about 37.6 ft.

### Combined shapes

A **composite shape** is made of simpler shapes.

1. Split it into rectangles, triangles or trapezoids (or see it as a big shape with a piece cut out).
2. Find each area.
3. Add the parts, or subtract the removed part.
4. Check all units match, and give square units.

For flooring, area tells how much material you need.

### L-shaped room

An L-shaped room is a 12 ft by 10 ft rectangle with a 4 ft by 3 ft corner cut out. Find the floor area.

1. Big rectangle: $12 \times 10 = 120$.
2. Missing corner: $4 \times 3 = 12$.
3. $120 - 12 = 108$.

Answer: $108\ \text{ft}^2$.

### Finding a missing side

To work backward, write the formula with the unknown, put in the numbers you know, then solve the equation.

1. Write the formula, e.g. $A = lw$ or $P = 2l + 2w$.
2. Substitute known values.
3. Undo operations: divide, or subtract then divide.
4. Check by plugging back in.

### Missing width from perimeter

A rectangle has perimeter 50 m and length 15 m. Find the width.

1. $50 = 2(15) + 2w$.
2. $50 = 30 + 2w$.
3. $20 = 2w$, so $w = 10$.
4. Check: $2(15)+2(10)=50$. ✓

Answer: 10 m.

### Missing height from area

A triangle has area 48 in² and base 12 in. Find the height.

1. $48 = \frac{1}{2}(12)h = 6h$.
2. $h = 48 \div 6 = 8$.

Answer: 8 in.

### Buying flooring

A hallway is 20 ft long and 4 ft wide, and attached to it is a triangular entry with base 4 ft and height 3 ft. Area: $20 \times 4 = 80$, plus $\frac{1}{2}(4)(3) = 6$, total $86\ \text{ft}^2$. If tile is $\$3$ per square foot, the cost is $86 \times 3 = \$258$.

### Formulas at a glance

| Shape | Perimeter | Area |
|---|---|---|
| Rectangle | $2l+2w$ | $lw$ |
| Square | $4s$ | $s^2$ |
| Parallelogram | $2a+2b$ | $bh$ |
| Triangle | add 3 sides | $\frac{1}{2}bh$ |
| Trapezoid | add 4 sides | $\frac{1}{2}(b_1+b_2)h$ |

### Common mistakes

- Using the slanted side as the height. Height must be at a right angle to the base.
- Forgetting the $\frac{1}{2}$ for triangles and trapezoids. Always halve.
- Mixing up perimeter and area. Perimeter is length (ft); area is square units (ft²).
- Adding only two sides of a rectangle. Use $2l + 2w$.
- In a trapezoid, using a leg instead of the height, or multiplying the bases instead of adding.
- Solving $P = 2l + 2w$ for $w$ by forgetting to subtract $2l$ before dividing.

### Remember

Perimeter adds side lengths; area uses base times perpendicular height (halved for triangles and trapezoids). To find a missing side, write the formula, substitute, and solve.

### Recap

- Perimeter = sum of all sides.
- Rectangle and parallelogram area: $bh$; use the perpendicular height.
- Triangle area: $\frac{1}{2}bh$ with any base and its matching height.
- Trapezoid area: $\frac{1}{2}(b_1+b_2)h$.
- Composite shapes: split, then add or subtract areas, in square units.
- Missing side: formula, substitute, solve, check.

### Check your understanding

1. A rectangular garden is 14 m long and 9 m wide. How much fencing goes all the way around it?

   **A. $46$ m** (correct)
   B. $126$ m
   C. $23$ m
   D. $32$ m

   *Why:* $P = 2(14)+2(9) = 46$ m. 126 is the area, found by multiplying.

2. A parallelogram has base 10 cm, slanted side 6 cm and perpendicular height 5 cm. What is its area in cm²?

   A. $60$
   B. $30$
   **C. $50$** (correct)
   D. $16$

   *Why:* $A = bh = 10 \times 5 = 50$. Using the slanted side gives 60, which is wrong because it is not perpendicular to the base.

3. A triangle has base 18 ft and perpendicular height 7 ft. What is its area in ft²?

   A. $126$
   B. $25$
   C. $31.5$
   **D. $63$** (correct)

   *Why:* $A=\frac{1}{2}(18)(7)=63$. Giving 126 forgets the one half.

4. A trapezoid has parallel sides 8 m and 12 m, height 5 m, and legs of 5 m and about 6.4 m. What is its area in m²?

   **A. $50$** (correct)
   B. $100$
   C. $60$
   D. $25$

   *Why:* $A=\frac{1}{2}(8+12)(5)=50$. 100 forgets the one half.

5. A floor is a 10 ft by 8 ft rectangle with a 3 ft by 2 ft rectangle cut out of one corner. What is the floor area in ft²?

   A. $86$
   B. $80$
   **C. $74$** (correct)
   D. $36$

   *Why:* Subtract the missing corner: $80-6=74$. Adding gives 86, which is wrong because the corner is not part of the floor.

6. A rectangle has perimeter 44 cm and width 7 cm. What is its length in cm?

   A. $37$
   **B. $15$** (correct)
   C. $30$
   D. $22$

   *Why:* $44=2l+14$, so $2l=30$ and $l=15$. Choosing 30 forgets to divide by 2.

---

## 5.3 📐 Pythagorean Theorem: Missing Sides

*Find a missing side of a right triangle, test whether three lengths make a right triangle, and use the theorem in ladder, diagonal and area problems.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 10.3 Triangles, https://openstax.org/books/contemporary-mathematics/pages/10-3-triangles  
Hand corrections: 2 (blank note filled; notes matched to options; blank note filled)

**Terms**

- **Right triangle**: A triangle with one square corner, an angle of 90 degrees.
- **Hypotenuse**: The longest side of a right triangle, directly across from the right angle.
- **Leg**: One of the two shorter sides that meet at the right angle.
- **Pythagorean theorem**: In a right triangle, the squares of the legs add up to the square of the hypotenuse: $a^2+b^2=c^2$.
- **Right triangle test**: Three lengths make a right triangle only if the two smaller ones squared and added equal the longest one squared.
- **Hidden right triangle**: A right triangle you must see inside a picture or story, such as a ladder against a wall or half of a rectangle cut by its diagonal.

### The Pythagorean theorem

A **right triangle** has one square corner. The two sides that form that corner are the **legs**, called $a$ and $b$. The side across from the corner is the **hypotenuse**, called $c$. It is always the longest side.

The rule is:

$$a^2+b^2=c^2$$

To find a missing side:
1. Decide which side is missing. If it is the hypotenuse, it is the one across from the right angle.
2. Put the known numbers into $a^2+b^2=c^2$.
3. Solve for the squared unknown: add if it is $c^2$, subtract if it is a leg.
4. Take the square root. On the TI-30XS, press 2nd, then $x^2$ to get $\sqrt{\ }$, type the number, then close the bracket and press enter.

### Find the hypotenuse and a leg

**Hypotenuse.** Legs are 6 and 8.
1. $6^2+8^2=c^2$
2. $36+64=100=c^2$
3. $c=\sqrt{100}=10$.

**Leg.** Hypotenuse 13, one leg 5.
1. $5^2+b^2=13^2$, so $25+b^2=169$.
2. $b^2=169-25=144$.
3. $b=\sqrt{144}=12$.

**Not a perfect square.** Legs 3 and 5: $9+25=34$, so $c=\sqrt{34}\approx5.83$. Keys: 2nd, $x^2$, 34, enter.

### Testing for a right triangle

If three lengths are given, the theorem works in reverse. The triangle is a right triangle only when the squares match.
1. Find the longest length. Call it $c$.
2. Square the two shorter lengths and add them.
3. Square the longest length.
4. If the two results are equal, it is a right triangle. If not, it is not.

### Is it a right triangle?

Sides 7, 24, 25.
1. Longest is 25. $7^2+24^2=49+576=625$.
2. $25^2=625$.
3. They match, so it is a right triangle.

Sides 4, 5, 7.
1. $4^2+5^2=16+25=41$.
2. $7^2=49$.
3. $41\ne49$, so it is not a right triangle.

### Hidden right triangles in real settings

Many word problems hide a right triangle. Look for these:
- A ladder against a wall: the wall and ground make the right angle, and the ladder is the hypotenuse.
- A rectangle's diagonal: it cuts the rectangle into two right triangles, and the diagonal is the hypotenuse.
- A distance across a grid: the horizontal and vertical changes are the legs.

Steps: 1. Sketch it. 2. Mark the right angle and label the sides. 3. Use $a^2+b^2=c^2$. 4. Sometimes use the found side in an area, $A=\frac12 bh$, where the base and height are the two legs.

### Height first, then area

A triangle has a flat base of 10 cm and two equal slanted sides of 13 cm. Find its area.
1. Drop a straight line from the top to the middle of the base. It splits the base into 5 and 5 and makes a right triangle with hypotenuse 13.
2. $5^2+h^2=13^2$, so $h^2=169-25=144$ and $h=12$.
3. Area $=\frac12(10)(12)=60$ square cm.

### A ladder on a wall

A 15 ft ladder must reach a window 12 ft above the ground. How far from the wall should its foot be? The ladder is the hypotenuse, so $x^2+12^2=15^2$. Then $x^2=225-144=81$, and $x=9$ ft.

### Finding which side

| Missing | Setup | Operation before the root |
|---|---|---|
| Hypotenuse $c$ | $c^2=a^2+b^2$ | Add |
| Leg $a$ or $b$ | $a^2=c^2-b^2$ | Subtract |
| Right-triangle test | $a^2+b^2$ vs $c^2$ | Compare |

### Common mistakes

- Adding the sides instead of the squares ($6+8=14$). Square first, then add.
- Forgetting the last step. $c^2=100$ means $c=10$, not 100.
- Adding when a leg is missing. A leg needs subtraction: $c^2-b^2$.
- Using the wrong side as $c$. It is always the longest side, across from the right angle.
- Taking $\sqrt{a^2+b^2}$ and getting $a+b$. The root of a sum is not the sum of the roots.
- Testing with a shorter side as $c$. Always put the longest side on its own.

### Remember

In a right triangle, $a^2+b^2=c^2$ with $c$ the longest side. Add squares to find the hypotenuse, subtract to find a leg, and always finish with the square root.

### Recap

- The theorem: $a^2+b^2=c^2$, where $c$ is the hypotenuse.
- Hypotenuse: add the squares, then take the square root.
- Leg: subtract the squares, then take the square root.
- Test three lengths by comparing the two smaller squares added with the largest squared.
- Draw ladders, diagonals and distances as right triangles.
- Use a found height in $A=\frac12bh$ when an area is asked.

### Check your understanding

1. A right triangle has legs 9 and 12. What is the hypotenuse?

   **A. $15$** (correct)
   B. $21$
   C. $225$
   D. $\sqrt{63}$

   *Why:* $81+144=225$, and $\sqrt{225}=15$. Choosing 21 adds the sides without squaring.

2. The hypotenuse of a right triangle is 17 and one leg is 8. What is the other leg?

   A. $9$
   **B. $15$** (correct)
   C. $\sqrt{353}$
   D. $225$

   *Why:* $17^2-8^2=289-64=225$, and $\sqrt{225}=15$. The $\sqrt{353}$ comes from adding instead of subtracting.

3. Which set of lengths forms a right triangle?

   A. $5,\ 6,\ 8$
   B. $6,\ 8,\ 11$
   **C. $8,\ 15,\ 17$** (correct)
   D. $7,\ 8,\ 12$

   *Why:* $8^2+15^2=64+225=289=17^2$. The others do not match: for example $25+36=61\ne64$.

4. A rectangle is 20 m long and 15 m wide. How long is its diagonal?

   A. $35$ m
   B. $5$ m
   C. $625$ m
   **D. $25$ m** (correct)

   *Why:* The diagonal is a hypotenuse: $400+225=625$, and $\sqrt{625}=25$. The 35 adds the sides.

5. A triangle has base 16 cm and two equal sides of 10 cm. What is its area?

   **A. $48$ cm²** (correct)
   B. $80$ cm²
   C. $96$ cm²
   D. $60$ cm²

   *Why:* Half the base is 8, so $h=\sqrt{100-64}=6$. Area $=\frac12(16)(6)=48$. Using 10 as the height gives 80.

---

## 5.4 📐 Similar Figures and Missing Lengths

*You will be able to recognize similar triangles and quadrilaterals, solve proportions for missing lengths, and use the scale factor to compare perimeters and areas.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 10.3 Triangles, https://openstax.org/books/contemporary-mathematics/pages/10-3-triangles  

**Terms**

- **similar figures**: Shapes with the same angles and sides that are all in the same ratio, so one is a scaled copy of the other.
- **corresponding sides**: Sides in the same position in two similar figures, such as the two shortest sides.
- **ratio**: A comparison of two numbers by division, such as $3:5$ or $\frac{3}{5}$.
- **proportion**: An equation saying two ratios are equal, such as $\frac{a}{b}=\frac{c}{d}$.
- **cross multiplication**: Solving a proportion by setting $ad=bc$ for $\frac{a}{b}=\frac{c}{d}$.
- **scale factor**: The number $k$ you multiply every length of one figure by to get the matching length of the similar figure.

### Similar figures

Two figures are **similar** if they have the same shape but maybe a different size. A photo and its enlarged print are similar. Two conditions must hold: all matching angles are equal, and all matching sides are in the same ratio.

**Corresponding sides** are sides in the same position. In triangles $ABC$ and $DEF$ with $A=D$, $B=E$, $C=F$, side $AB$ matches $DE$, $BC$ matches $EF$, and $AC$ matches $DF$.

How to check:
1. Match the angles. The side between two angles matches the side between the same two angles in the other figure.
2. Divide each side of one figure by its partner. If every ratio is the same number, the figures are similar.

For triangles, equal angles alone are enough. If two angles match, the third must match too, because angles add to $180^\circ$. For quadrilaterals you need both: equal angles and proportional sides. A square and a rectangle have equal angles but are usually not similar.

### Solving proportions

A **ratio** compares two numbers by division, like $\frac{3}{5}$. A **proportion** says two ratios are equal: $\frac{a}{b}=\frac{c}{d}$.

To solve a proportion with an unknown $x$:
1. Cross multiply: $a\cdot d=b\cdot c$.
2. Divide both sides by the number multiplying $x$.
3. Check that the answer makes sense.

For word problems, put the same kind of quantity in the same position on both sides, such as miles over inches on each side.

Percent proportions: a percent means out of 100. Write $\frac{\text{part}}{\text{whole}}=\frac{\%}{100}$. For "what is 20% of 60?", write $\frac{x}{60}=\frac{20}{100}$, so $100x=1200$ and $x=12$.

### Solve a proportion

Solve $\frac{x}{12}=\frac{15}{20}$.

1. Cross multiply: $20x=12\cdot 15=180$.
2. Divide by 20: $x=9$.
3. Check: $\frac{9}{12}=0.75$ and $\frac{15}{20}=0.75$. 

Answer: $x=9$. On the TI-30XS you can type $12\times15\div20$ and press ENTER.

### Missing lengths in similar figures

Because corresponding sides are in the same ratio, you can find a missing side with a proportion.

1. Draw or picture both figures and match the corresponding sides.
2. Write a proportion with the same figure on top on both sides: $\frac{\text{side in figure 1}}{\text{matching side in figure 2}}=\frac{\text{another side in figure 1}}{\text{its match in figure 2}}$.
3. Put $x$ for the unknown, cross multiply and solve.

This works for shadows (a person and a tree in the same sun make similar triangles), maps (map distance and real distance share a scale), and scale drawings.

### Similar triangles

Triangle $ABC$ is similar to triangle $DEF$. $AB=6$, $BC=9$, and $DE=10$. Find $EF$.

1. $AB$ matches $DE$, and $BC$ matches $EF$.
2. Write $\frac{6}{10}=\frac{9}{x}$.
3. Cross multiply: $6x=90$.
4. Divide: $x=15$.

Answer: $EF=15$. Check: scale factor $10\div6\approx1.67$, and $9\times1.67=15$.

### Shadow problem

A 5 ft post casts a 4 ft shadow. At the same time a tree casts a 28 ft shadow. How tall is the tree?

1. Sun rays make similar triangles: $\frac{\text{height}}{\text{shadow}}$ is equal for both.
2. $\frac{5}{4}=\frac{h}{28}$.
3. $4h=140$, so $h=35$.

Answer: the tree is 35 ft tall.

### Scale factor, perimeter and area

The **scale factor** $k$ is the number you multiply lengths by to go from one similar figure to the other: $k=\frac{\text{new length}}{\text{old length}}$.

- Every length, including the perimeter, is multiplied by $k$.
- Area is multiplied by $k^2$, because area is length times length.

So if $k=3$, perimeter is 3 times bigger and area is 9 times bigger. If $k=\frac12$, perimeter is half and area is one quarter. You need the perimeter and area ideas: perimeter adds the sides, and a rectangle's area is base times height.

### Perimeter and area with a scale factor

Rectangle A is 4 by 6. Rectangle B is similar, and its short side is 10. Compare them.

1. Scale factor: $k=\frac{10}{4}=2.5$.
2. Rectangle B's long side: $6\times2.5=15$.
3. Perimeters: A is $2(4+6)=20$, B is $2(10+15)=50$. Check: $20\times2.5=50$.
4. Areas: A is $24$, B is $150$. Check: $24\times2.5^2=24\times6.25=150$.

Answer: perimeter is 2.5 times larger, and area is 6.25 times larger.

### Reading a map

A map shows two towns 3.5 inches apart. The scale says 2 inches = 50 miles. Write $\frac{2}{50}=\frac{3.5}{x}$. Then $2x=175$ and $x=87.5$. The towns are 87.5 miles apart.

### Scaling summary

| Quantity | Multiplied by | If $k=3$ |
|---|---|---|
| Side lengths | $k$ | 3 times |
| Perimeter | $k$ | 3 times |
| Area | $k^2$ | 9 times |
| Angles | unchanged | same |

### Common mistakes

- **Matching the wrong sides.** Pairing a short side with a long side gives a wrong answer. Match by the angles at the ends of each side.
- **Flipping one ratio.** Keep the same figure on top on both sides.
- **Doubling the area when lengths double.** Area goes up by $k^2$, so doubling lengths makes area 4 times bigger.
- **Assuming equal angles make quadrilaterals similar.** Check the sides too.
- **Mixing units.** Use the same units on both sides of a proportion, or keep matching units in the same position.

### Key idea

Similar figures have equal angles and sides in the same ratio, so a proportion of corresponding sides finds any missing length. Lengths and perimeters scale by $k$, and areas scale by $k^2$.

### Summary

- Similar figures: equal angles and proportional corresponding sides.
- Solve a proportion by cross multiplying and dividing.
- Keep corresponding sides in matching positions in the proportion.
- Use proportions for shadows, maps and scale drawings.
- Scale factor $k$: perimeter $\times k$, area $\times k^2$.

### Check your understanding

1. Triangle $PQR$ has sides 4, 6 and 8. Triangle $XYZ$ has sides 6, 9 and 12. What is true?

   **A. They are similar, with each side of $XYZ$ being $1.5$ times the matching side** (correct)
   B. They are similar, because each side of $XYZ$ is $2$ larger than the matching side
   C. They are not similar, because the sides are different lengths
   D. They are not similar, because the sides do not add to the same total

   *Why:* $6\div4=9\div6=12\div8=1.5$, so the sides are proportional and the triangles are similar. Adding a fixed amount does not keep the ratios equal.

2. Solve $\frac{7}{x}=\frac{21}{30}$.

   **A. $x=10$** (correct)
   B. $x=14$
   C. $x=90$
   D. $x=3$

   *Why:* Cross multiply: $21x=7\cdot30=210$, so $x=10$. Choosing 90 comes from multiplying 21 by 30 and dividing by 7, which are the wrong numbers.

3. A 6 ft person casts a 5 ft shadow. At the same time a flagpole casts a 30 ft shadow. How tall is the flagpole?

   **A. $36$ ft** (correct)
   B. $25$ ft
   C. $5$ ft
   D. $30$ ft

   *Why:* $\frac{6}{5}=\frac{h}{30}$, so $5h=180$ and $h=36$. Subtracting gives 25, but similar figures scale by multiplying, not by a fixed amount.

4. Triangles $ABC$ and $DEF$ are similar. $AB=8$ matches $DE=12$. If $BC=10$, what is the matching side $EF$?

   **A. $15$** (correct)
   B. $6.67$
   C. $14$
   D. $12$

   *Why:* $\frac{8}{12}=\frac{10}{x}$, so $8x=120$ and $x=15$. The answer 6.67 comes from flipping the ratio.

5. A small square has side 3 and a similar square has side 9. How many times larger is the area of the big square?

   **A. $9$** (correct)
   B. $3$
   C. $6$
   D. $27$

   *Why:* $k=9\div3=3$, and area scales by $k^2=9$. Choosing 3 is the scale factor, which applies to perimeter.

6. A drawing of a room has a perimeter of 20 in and an area of 24 sq in. The real room is 10 times larger in length. What is the real area?

   **A. $2400$ sq in** (correct)
   B. $240$ sq in
   C. $200$ sq in
   D. $24000$ sq in

   *Why:* Area scales by $k^2=100$, so $24\times100=2400$. Multiplying by 10 only would be right for perimeter, not area.

---

## 5.5 ⭕ Circles: Circumference and Area

*You will be able to find the circumference and area of a circle, work backward to the radius, and solve problems with shapes made from circles and rectangles.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 10.4 Polygons, Perimeter, and Circumference, https://openstax.org/books/contemporary-mathematics/pages/10-4-polygons-perimeter-and-circumference; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 10.6 Area, https://openstax.org/books/contemporary-mathematics/pages/10-6-area  
Hand corrections: 1 (TI-30XS: pi is the main function of its key)

**Terms**

- **radius**: The distance from the center of a circle to its edge.
- **diameter**: The distance across a circle through its center, equal to twice the radius.
- **circumference**: The distance around a circle, like the perimeter of a polygon.
- **pi**: The number $\pi \approx 3.14159$, the circumference of any circle divided by its diameter.
- **area of a circle**: The amount of flat space inside a circle, found with $A=\pi r^2$ and measured in square units.
- **semicircle**: Half of a circle.
- **composite shape**: A figure made by joining or cutting simpler shapes such as rectangles and circles.

### Circumference: the distance around

The **radius** $r$ goes from the center to the edge. The **diameter** $d$ goes all the way across through the center, so $d=2r$. The **circumference** $C$ is the distance around the circle.

The formulas are:
$$C=2\pi r \qquad C=\pi d$$
1. Find the radius or diameter.
2. Use $C=\pi d$ if you have the diameter, or $C=2\pi r$ if you have the radius.
3. On the TI-30XS, press the $\pi$ key instead of typing 3.14.

Circumference is a length, so the unit is plain (cm, ft).

### Circumference of a wheel

A bike wheel has a diameter of 26 inches. How far does it roll in one turn?
1. One turn equals the circumference: $C=\pi d$.
2. $C=\pi \times 26$.
3. Keys: 26 × $\pi$ ENTER, giving 81.68.

Answer: about 81.7 inches.

### Area: the space inside

The **area** of a circle is the flat space inside it:
$$A=\pi r^2$$
The $r^2$ means $r\times r$. Square the radius first, then multiply by $\pi$.
1. If you have the diameter, halve it to get the radius.
2. Square the radius.
3. Multiply by $\pi$.

Area is in square units (such as $\text{ft}^2$). On the TI-30XS: $\pi$ × 5 $x^2$ ENTER.

### Area of a round table

A table top has a diameter of 8 feet. Find its area.
1. Radius: $8\div 2=4$ ft.
2. $A=\pi\times 4^2=16\pi$.
3. Keys: $\pi$ × 4 $x^2$ ENTER gives 50.27.

Answer: about 50.3 square feet.

### Working backward to the radius

Sometimes you are given $C$ or $A$ and need $r$.

From circumference: $C=2\pi r$, so divide both sides by $2\pi$:
$$r=\frac{C}{2\pi}$$
From area: $A=\pi r^2$, so divide by $\pi$, then take the square root:
$$r=\sqrt{\frac{A}{\pi}}$$
On the TI-30XS use the square root key ($\sqrt{\ }$) and put the whole division inside it. For the circumference, use a fraction: C ÷ (2 × $\pi$), with brackets around the bottom.

### Radius from circumference and from area

a) A circle has circumference 37.7 cm. Find $r$.
1. $r=37.7\div(2\pi)$.
2. Keys: 37.7 ÷ ( 2 × $\pi$ ) ENTER gives 6.0.
Answer: $r\approx 6$ cm.

b) A circular rug has area 28.3 square feet. Find $r$.
1. $r=\sqrt{28.3\div\pi}$.
2. $28.3\div\pi\approx 9.0$.
3. $\sqrt{9.0}=3$.
Answer: $r\approx 3$ ft (diameter about 6 ft).

### Shapes made from circles and rectangles

A **composite shape** is built from simpler pieces. A **semicircle** is half a circle, so its area is $\frac12\pi r^2$ and its curved length is $\frac12\cdot 2\pi r=\pi r$.
1. Split the figure into rectangles and circle parts.
2. Find each area (or length).
3. Add pieces that are joined. Subtract pieces that are cut out.

For perimeter, only count the outside edge. Edges where pieces join are inside, so leave them out.

### A track shape

A garden is a rectangle 10 m long and 6 m wide, with a semicircle added on each 6 m end. Find the area.
1. Rectangle: $10\times 6=60$ $\text{m}^2$.
2. Two semicircles of diameter 6 make one full circle with $r=3$: $\pi\times 3^2=9\pi\approx 28.27$.
3. Total: $60+28.27=88.27$.

Answer: about 88.3 $\text{m}^2$.

The fence around it: two straight sides $2\times10=20$, plus one full circle $\pi\times 6\approx18.85$. Total about 38.9 m.

### Pizza value

A 10-inch pizza costs $\$8$. A 14-inch pizza costs $\$14$. Areas: $\pi\times5^2\approx78.5$ and $\pi\times7^2\approx153.9$ square inches. Cost per square inch: $8\div78.5\approx\$0.102$ and $14\div153.9\approx\$0.091$. The larger pizza is the better value, because area grows with the square of the radius.

### Circumference versus area

| | Circumference | Area |
|---|---|---|
| Measures | Distance around | Space inside |
| Formula | $2\pi r$ or $\pi d$ | $\pi r^2$ |
| Units | cm, ft | $\text{cm}^2$, $\text{ft}^2$ |
| Find $r$ | $C\div(2\pi)$ | $\sqrt{A\div\pi}$ |

### Common mistakes

- **Using the diameter in $\pi r^2$.** Halve the diameter first.
- **Doing $(\pi r)^2$ instead of $\pi r^2$.** Square only $r$.
- **Mixing up the formulas.** Area has squared units; circumference does not.
- **Forgetting the square root** when finding $r$ from area.
- **Counting inside edges** in a composite perimeter. Only count the outer boundary.
- **Using a full circle for a semicircle.** Halve it.

### Remember

Circumference is $2\pi r$ (distance around); area is $\pi r^2$ (space inside). Always get the radius first, and to work backward undo the formula: divide by $2\pi$, or divide by $\pi$ and take a square root.

### Recap

- $d=2r$.
- $C=2\pi r=\pi d$.
- $A=\pi r^2$, in square units.
- $r=C/(2\pi)$ and $r=\sqrt{A/\pi}$.
- Composite shapes: add joined parts, subtract cut-out parts.
- A semicircle is half the area and half the circumference of the full circle (plus its straight edge if needed).

### Check your understanding

1. A circular pond has a diameter of 10 feet. About how long is its edge?

   **A. 31.4 feet** (correct)
   B. 62.8 feet
   C. 78.5 feet
   D. 15.7 feet

   *Why:* $C=\pi d=10\pi\approx31.4$ feet. 62.8 comes from doubling the diameter as if it were the radius.

2. A circular rug has a diameter of 6 feet. What is its area?

   A. $36\pi$ sq ft
   **B. $9\pi$ sq ft** (correct)
   C. $6\pi$ sq ft
   D. $12\pi$ sq ft

   *Why:* The radius is 3, so $A=\pi\times3^2=9\pi$. Using 6 as the radius gives $36\pi$.

3. A circle has area $49\pi$ square meters. What is its radius?

   A. $49$ m
   B. $24.5$ m
   **C. $7$ m** (correct)
   D. $14$ m

   *Why:* $\pi r^2=49\pi$ gives $r^2=49$, so $r=7$. Dividing by 2 (24.5) treats it like a circumference problem.

4. A tree trunk has a circumference of $62.8$ inches. About what is its radius?

   A. 20 in
   **B. 10 in** (correct)
   C. 5 in
   D. 31.4 in

   *Why:* $r=62.8\div(2\pi)\approx10$. 20 is the diameter, which is not the radius.

5. A rectangle 8 ft by 4 ft has a semicircle of diameter 4 ft added on one 4 ft end. What is the total area?

   A. $32+4\pi$ sq ft
   **B. $32+2\pi$ sq ft** (correct)
   C. $32+8\pi$ sq ft
   D. $32+16\pi$ sq ft

   *Why:* Rectangle is 32. The semicircle has $r=2$, so area $=\frac12\pi(2^2)=2\pi$. Using a full circle gives $4\pi$.

6. A square plate 10 cm on a side has a circular hole of radius 2 cm cut out. What area remains?

   A. $100+4\pi$ sq cm
   B. $100-2\pi$ sq cm
   C. $96\pi$ sq cm
   **D. $100-4\pi$ sq cm** (correct)

   *Why:* Subtract the hole: $100-\pi(2^2)=100-4\pi$. Adding it is wrong because the hole removes material.

---

## 5.6 ⭕ Central and Inscribed Angles in Circles

*Find missing angle and arc measures using central angles, inscribed angles, and angles that stand on a diameter.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 10.2 Angles, https://openstax.org/books/contemporary-mathematics/pages/10-2-angles  

**Terms**

- **arc**: A piece of the circle's edge between two points on the circle.
- **central angle**: An angle whose point (vertex) is at the center of the circle and whose sides reach the circle.
- **inscribed angle**: An angle whose point (vertex) is on the circle and whose sides are two chords of the circle.
- **intercepted arc**: The arc that lies inside an angle, between the points where the angle's sides meet the circle.
- **diameter**: A chord through the center of the circle; it cuts the circle into two arcs of 180 degrees.

### Central angles and arcs

An **arc** is a piece of the edge of a circle. A **central angle** has its point at the center of the circle. Its two sides cut off an arc.

**Rule:** a central angle has the same degree measure as the arc it cuts off.

1. Find the central angle.
2. The arc it cuts off has the same number of degrees.

A full circle is $360^\circ$. All the arcs around a circle add up to $360^\circ$. A straight angle at the center (a diameter) cuts off $180^\circ$. Two angles that add to $180^\circ$ are supplementary, so this helps when a central angle sits on a straight line.

### Finding an arc from the center

A circle has center $O$. Points $A$, $B$, $C$ lie on it. Angle $AOB = 70^\circ$ and arc $BC = 110^\circ$. Find arc $CA$, the rest of the circle.

1. Arc $AB$ equals its central angle: $70^\circ$.
2. Arcs around the circle add to $360^\circ$.
3. $360 - 70 - 110 = 180$.

Arc $CA = 180^\circ$.

### Inscribed angles

An **inscribed angle** has its point on the circle, and its sides are chords. The **intercepted arc** is the arc inside the angle, between its sides.

**Rule:** an inscribed angle is half its intercepted arc.

$$\text{angle} = \tfrac{1}{2}\times \text{arc}$$

1. Find the intercepted arc.
2. To get the angle, divide the arc by 2.
3. To get the arc, multiply the angle by 2.

So an inscribed angle is smaller than the central angle on the same arc.

### Angle from arc, and arc from angle

(a) An inscribed angle intercepts an arc of $116^\circ$. Angle $= 116 \div 2 = 58^\circ$.

(b) An inscribed angle $\angle PQR = 35^\circ$. Find arc $PR$.
Arc $= 2 \times 35 = 70^\circ$.

On the TI-30XS, press 116 ÷ 2 ENTER for part (a).

### Inscribed angle on a diameter

A diameter cuts a circle into two arcs of $180^\circ$ each. Take an inscribed angle whose sides go to the two ends of a diameter. Its intercepted arc is $180^\circ$.

Half of $180^\circ$ is $90^\circ$. So **an inscribed angle that stands on a diameter is a right angle.**

This helps in less familiar figures. If a triangle is drawn in a circle with one side as a diameter, the angle opposite that side is $90^\circ$. Then the other two angles add up to $90^\circ$.

### Triangle with a diameter

Triangle $ABC$ is inscribed in a circle. Side $AB$ is a diameter and angle $A = 38^\circ$. Find angle $C$ and angle $B$.

1. $AB$ is a diameter, so angle $C$ stands on it: $C = 90^\circ$.
2. Angles in a triangle add to $180^\circ$.
3. $B = 180 - 90 - 38 = 52^\circ$.

Angle $C = 90^\circ$ and angle $B = 52^\circ$. Check: arc $BC = 2\times 38 = 76^\circ$, and arc $AC = 2\times 52 = 104^\circ$. These add to $180^\circ$.

### A round garden

A circular garden has a path across its middle (a diameter). You stand at a point on the garden edge and look at the two ends of the path. The angle between your two lines of sight is always $90^\circ$, wherever you stand on the edge. Builders use this to check square corners against a round shape.

### Central vs. inscribed angles

| Angle | Point is at | Relation to arc | Arc $100^\circ$ gives |
|---|---|---|---|
| Central | Center | Equal to arc | $100^\circ$ |
| Inscribed | On the circle | Half the arc | $50^\circ$ |
| Inscribed on diameter | On the circle | Half of $180^\circ$ | $90^\circ$ |

### Common mistakes

- **Halving a central angle.** A central angle equals its arc; do not divide by 2. Check where the angle's point is.
- **Not halving an inscribed angle.** Its arc is twice the angle. Check that the point is on the circle.
- **Using the wrong arc.** Use the arc inside the angle, not the rest of the circle.
- **Forgetting 360.** Arcs around a circle total $360^\circ$, not $180^\circ$. Use $180^\circ$ only for half circles.
- **Missing the diameter.** If a side passes through the center, the angle on it is $90^\circ$.

### Remember

A central angle equals its arc, and an inscribed angle is half its arc. An angle that stands on a diameter sees a $180^\circ$ arc, so it is $90^\circ$.

### Recap

- A central angle has its point at the center and equals its arc.
- A full circle is $360^\circ$; a half circle is $180^\circ$.
- An inscribed angle has its point on the circle and is half its intercepted arc.
- An arc is twice its inscribed angle.
- An inscribed angle on a diameter is $90^\circ$.
- Use triangle angle sums ($180^\circ$) with these facts in unfamiliar figures.

### Check your understanding

1. Two radii of a circle form a central angle of $85^\circ$. What is the measure of the arc it cuts off, in degrees?

   **A. $85$** (correct)
   B. $42.5$
   C. $170$
   D. $275$

   *Why:* A central angle equals its arc, so the arc is $85^\circ$. Choosing $42.5$ halves it, which is the rule for inscribed angles, not central angles.

2. An inscribed angle intercepts an arc of $140^\circ$. What is the angle, in degrees?

   A. $280$
   B. $140$
   **C. $70$** (correct)
   D. $40$

   *Why:* An inscribed angle is half its arc: $140\div 2=70$. Choosing $140$ treats it like a central angle.

3. An inscribed angle measures $32^\circ$. What is the measure of its intercepted arc, in degrees?

   A. $16$
   B. $32$
   C. $148$
   **D. $64$** (correct)

   *Why:* The arc is twice the inscribed angle: $2\times 32=64$. Choosing $16$ halves the angle, which goes the wrong way.

4. Triangle $ABC$ is inscribed in a circle and $AC$ is a diameter. Angle $A=25^\circ$. What is angle $C$, in degrees?

   **A. $65$** (correct)
   B. $90$
   C. $155$
   D. $25$

   *Why:* Angle $B$ stands on the diameter, so $B=90^\circ$. Then $C=180-90-25=65$. Choosing $90$ gives angle $B$, not angle $C$.

5. Points $P$ and $Q$ are ends of a diameter. $R$ is on the circle with arc $PR=50^\circ$ (not containing $Q$). What is angle $PQR$, in degrees?

   A. $50$
   B. $130$
   **C. $25$** (correct)
   D. $40$

   *Why:* Angle $PQR$ is inscribed and intercepts arc $PR=50^\circ$, so it is $25^\circ$. Choosing $50$ forgets to halve.

---

## 5.7 🍕 Sector Area and Arc Length

*You will be able to find the area and arc length of a sector from its central angle and radius, and to work backward to find an unknown angle or radius.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 10.6 Area, https://openstax.org/books/contemporary-mathematics/pages/10-6-area  
Hand corrections: 3 (wrong key: 8 pi / 64 pi = 1/8 of 360 = 45 degrees; matches the corrected key; drafting remark removed)

**Terms**

- **sector**: A slice of a circle bounded by two radii and the arc between them.
- **central angle**: The angle at the center of a circle between the two radii of a sector, measured in degrees.
- **arc length**: The distance along the curved edge of a sector.
- **fraction of the circle**: The central angle divided by 360, which tells how much of the whole circle the sector uses.

### Sector area: a slice of the circle

A **sector** is a slice of a circle, like a pizza slice. Its **central angle** is the angle at the center, between the two straight edges (radii).

A full circle turns 360 degrees. So a sector with angle $\theta$ uses the fraction $\frac{\theta}{360}$ of the circle.

1. Find the fraction $\frac{\theta}{360}$.
2. Find the whole circle area $\pi r^2$.
3. Multiply them.

$$A=\frac{\theta}{360}\times\pi r^2$$

### Area of a pizza slice

A pizza has radius 9 inches. One slice has a central angle of 45 degrees. Find its area.

1. Fraction: $\frac{45}{360}=\frac18$.
2. Whole circle: $\pi\times 9^2=81\pi$.
3. Slice: $\frac18\times 81\pi=\frac{81\pi}{8}\approx 31.8$.

Answer: about 31.8 square inches. On the TI-30XS press: 45 ÷ 360 × π × 9 x² ENTER.

### Arc length: the curved edge

**Arc length** is the distance along the curve of the sector. It uses the same fraction, but of the circumference $2\pi r$ (the distance around the whole circle).

1. Find the fraction $\frac{\theta}{360}$.
2. Find the circumference $2\pi r$.
3. Multiply them.

$$L=\frac{\theta}{360}\times 2\pi r$$
Area is in square units. Length is in plain units.

### Length of a curved path

A garden path curves along a circle of radius 20 feet through a central angle of 90 degrees. How long is the path?

1. Fraction: $\frac{90}{360}=\frac14$.
2. Circumference: $2\pi\times 20=40\pi$.
3. Path: $\frac14\times 40\pi=10\pi\approx 31.4$.

Answer: about 31.4 feet.

### Finding the angle or radius

Sometimes the area or length is given and the angle is missing. Use the formula and solve for the fraction first.

1. Divide the given sector area by $\pi r^2$ (or the arc length by $2\pi r$). This gives the fraction $\frac{\theta}{360}$.
2. Multiply that fraction by 360 to get $\theta$.

To find a missing radius, put the known angle fraction into the formula and solve for $r$. For area, solve $r^2$ and then take the square root.

### Find the angle from area

A sprinkler waters a sector of radius 10 feet. The watered area is $25\pi$ square feet. Find the central angle.

1. Whole circle: $\pi\times 10^2=100\pi$.
2. Fraction: $\frac{25\pi}{100\pi}=\frac14$.
3. Angle: $\frac14\times 360=90$.

Answer: 90 degrees.

### Find the radius from arc length

A sector with a 60 degree angle has arc length $4\pi$ cm. Find the radius.

1. Fraction: $\frac{60}{360}=\frac16$.
2. Write: $\frac16\times 2\pi r=4\pi$, so $\frac{\pi r}{3}=4\pi$.
3. Divide by $\pi$: $\frac r3=4$, so $r=12$.

Answer: 12 cm.

### Sprinkler coverage

A lawn sprinkler reaches 12 feet and turns through 120 degrees. The fraction is $\frac13$. The lawn area watered is $\frac13\times\pi\times 144=48\pi\approx 150.8$ square feet. That tells you how much grass one sprinkler covers, so you know how many sprinklers to buy.

### Area versus arc length

| Quantity | Whole circle | Sector formula | Units |
|---|---|---|---|
| Area | $\pi r^2$ | $\frac{\theta}{360}\pi r^2$ | square |
| Arc length | $2\pi r$ | $\frac{\theta}{360}2\pi r$ | plain |
| Angle from area | | $\theta=360\times\frac{A}{\pi r^2}$ | degrees |
| Angle from length | | $\theta=360\times\frac{L}{2\pi r}$ | degrees |

### Common mistakes

- **Mixing the formulas.** Using $2\pi r$ for area gives a length, not an area. Area has $r^2$ and length has $r$ only.
- **Using the diameter.** The formulas need the radius. If you are given a diameter, halve it first.
- **Forgetting the fraction.** The whole circle is not the answer. Always multiply by $\frac{\theta}{360}$.
- **Flipping the fraction.** Use angle over 360, not 360 over angle.
- **Forgetting to multiply by 360 at the end** when finding an angle. The division gives only a fraction.

### Key idea

A sector is the fraction $\frac{\theta}{360}$ of a circle. Multiply that fraction by the circle's area for sector area, or by the circumference for arc length. To find an unknown angle, divide to get the fraction and multiply by 360.

### Summary

- Sector fraction: $\frac{\theta}{360}$.
- Sector area: $\frac{\theta}{360}\pi r^2$.
- Arc length: $\frac{\theta}{360}2\pi r$.
- Unknown angle: divide by the whole-circle value, then multiply by 360.
- Unknown radius: put the fraction into the formula and solve.
- Use the radius, not the diameter.

### Check your understanding

1. A sector has radius 6 cm and a central angle of 60 degrees. What is its area?

   **A. $6\pi$ square cm** (correct)
   B. $12\pi$ square cm
   C. $36\pi$ square cm
   D. $2\pi$ square cm

   *Why:* The fraction is 60/360 = 1/6 and the circle area is 36π, so the sector is 6π. Choosing 2π comes from using 2πr, a length formula, instead of πr².

2. A curved path is an arc of a circle with radius 15 m and central angle 120 degrees. What is its length?

   A. $20\pi$ m
   **B. $10\pi$ m** (correct)
   C. $75\pi$ m
   D. $30\pi$ m

   *Why:* The fraction is 120/360 = 1/3 and the circumference is 30π, so the arc is 10π m. Choosing 75π comes from using the area formula, which gives square units.

3. A sector of a circle with radius 8 has area $8\pi$. What is its central angle?

   **A. $45^\circ$** (correct)
   B. $180^\circ$
   C. $60^\circ$
   D. $90^\circ$

   *Why:* The whole circle has area $64\pi$, so the sector is $\frac{8\pi}{64\pi}=\frac{1}{8}$ of it, and $\frac{1}{8}$ of $360^\circ$ is $45^\circ$. Choosing $90^\circ$ takes a quarter of the circle instead of an eighth.

---

## 6.1 🧠 Statements, And, Or and Not

*You will be able to write and negate statements using and, or, not, all, some and none, and judge their truth with truth tables.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 2.1 Statements and Quantifiers, https://openstax.org/books/contemporary-mathematics/pages/2-1-statements-and-quantifiers; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 2.2 Compound Statements, https://openstax.org/books/contemporary-mathematics/pages/2-2-compound-statements; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 2.3 Constructing Truth Tables, https://openstax.org/books/contemporary-mathematics/pages/2-3-constructing-truth-tables; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 2.6 De Morgan's Laws, https://openstax.org/books/contemporary-mathematics/pages/2-6-de-morgans-laws  
Hand corrections: 3 (nonsense option replaced; matches the new option; F, T, T, T is not-p or not-q, not p or q)

**Terms**

- **Statement**: A sentence that is either true or false, but not both.
- **Truth value**: The label true (T) or false (F) given to a statement.
- **Negation**: The statement 'not p', which has the opposite truth value of p.
- **Conjunction**: A statement 'p and q', true only when both parts are true.
- **Disjunction**: A statement 'p or q', true when at least one part is true (inclusive or).
- **Truth table**: A table showing the truth value of a compound statement for every combination of truth values of its parts.
- **De Morgan's laws**: The rules that not (p and q) means (not p) or (not q), and not (p or q) means (not p) and (not q).
- **Quantifier**: A word such as all, some or none that tells how many items a statement is about.

### Statements

A **statement** is a sentence that is true or false, but not both. Its **truth value** is T (true) or F (false).

Questions ('Is it raining?'), commands ('Close the door.') and opinions ('Blue is the best color.') are not statements. 'Paris is in France' is a true statement. '$3+4=9$' is a false statement. It is still a statement because it has a definite truth value.

To test a sentence, ask: can I say 'that is true' or 'that is false' about it?

### Negation

The **negation** of a statement $p$ is written $\neg p$ and read 'not $p$'. It always has the opposite truth value.

1. Take the statement.
2. Write a sentence that is true exactly when the original is false.

The negation of 'The door is open' is 'The door is not open'. The negation of '$x>5$' is '$x\le 5$', not '$x<5$'. Negating twice returns the original: $\neg(\neg p)$ has the same truth value as $p$.

### Statements and negations

Is 'Add 5 to 7' a statement? No, it is a command.

Is '$8$ is an even number' a statement? Yes, and it is true.

Negate 'The store is open.' Answer: 'The store is not open.' Since the original is true here, the negation is false.

### And and or

A **conjunction** is 'p and q' (written $p\wedge q$). It is true only if both parts are true.

A **disjunction** is 'p or q' (written $p\vee q$). It is true if at least one part is true. It is false only when both parts are false. In logic, 'or' is **inclusive**: both parts being true still makes it true.

Example: 'I have a dog or I have a cat' is true if I have a dog, a cat, or both.

### Judging and/or statements

Statements: $p$: '$5$ is odd' (T). $q$: '$6$ is odd' (F).

1. $p\wedge q$: T and F gives F, because one part is false.
2. $p\vee q$: T or F gives T, because one part is true.
3. $\neg q$: 'not (6 is odd)' is T.
4. $p\wedge\neg q$: T and T gives T.

Answer: F, T, T, T.

### Truth tables

A **truth table** lists every combination of truth values for the parts. With 2 statements there are $2^2=4$ rows. With 3 statements there are $2^3=8$ rows.

Steps:
1. List all combinations of T and F for the basic statements.
2. Add a column for each smaller piece, such as $\neg q$.
3. Fill the final column from those pieces.

| $p$ | $q$ | $p\wedge q$ | $p\vee q$ |
|---|---|---|---|
| T | T | T | T |
| T | F | F | T |
| F | T | F | T |
| F | F | F | F |

### A table with a negation

Build the table for $p\vee\neg q$.

1. Rows $(p,q)$: TT, TF, FT, FF.
2. $\neg q$ column: F, T, F, T.
3. $p\vee\neg q$: TT gives T or F = T. TF gives T or T = T. FT gives F or F = F. FF gives F or T = T.

Answer: T, T, F, T.

### Negating all, some, none, and, or

A quantifier tells how many. Negation rules:

1. Not 'All A are B' is 'Some A are not B'.
2. Not 'Some A are B' is 'No A are B' (none are).
3. Not 'No A are B' is 'Some A are B'.

**De Morgan's laws** negate and/or:
- not ($p$ and $q$) is (not $p$) **or** (not $q$).
- not ($p$ or $q$) is (not $p$) **and** (not $q$).

So the negation of 'It is cold and windy' is 'It is not cold or it is not windy'. The negation of 'I will walk or drive' is 'I will not walk and I will not drive'.

### Negating tricky sentences

Negate 'All the students passed.' Answer: 'Some student did not pass.' It is not 'No student passed'.

Negate 'Some cars are electric.' Answer: 'No cars are electric.'

Negate 'The soup is hot and salty.' Answer: 'The soup is not hot or not salty.'

Negate 'She likes tea or coffee.' Answer: 'She does not like tea and does not like coffee.'

### Job requirements

A job ad says: 'Applicants must have a license and a car.' Maria has a license but no car. The statement 'license and car' is T and F, so it is false. She does not qualify. Another ad says 'license or car'. Now T or F is true, so she qualifies. The negation of the first ad is 'lacks a license or lacks a car', which describes Maria.

### Rules at a glance

| Statement | Negation |
|---|---|
| $p$ | not $p$ |
| $p$ and $q$ | not $p$ or not $q$ |
| $p$ or $q$ | not $p$ and not $q$ |
| All are | Some are not |
| Some are | None are |
| None are | Some are |

### Common mistakes

- Negating 'all are' as 'none are'. One exception is enough to disprove 'all', so use 'some are not'.
- Keeping 'and' as 'and' when negating. De Morgan's laws switch and to or, and or to and.
- Reading 'or' as exclusive. In logic, both true still makes 'or' true.
- Negating '$x>5$' as '$x<5$'. The correct negation is $x\le5$.
- Treating questions or opinions as statements.

### Remember

'And' needs both parts true; 'or' needs at least one. To negate, flip the quantifier (all to some-not, some to none) and swap and with or.

### Recap

- A statement is true or false; questions, commands and opinions are not statements.
- The negation has the opposite truth value.
- $p\wedge q$ is true only if both are true; $p\vee q$ is false only if both are false.
- Truth tables have $2^n$ rows for $n$ statements.
- Not all = some are not; not some = none.
- De Morgan: not (p and q) = not p or not q; not (p or q) = not p and not q.

### Check your understanding

1. Which of these is a statement?

   A. Is 9 a prime number?
   B. Pick a number larger than 9.
   C. Pizza is the tastiest food.
   **D. The number 9 is not prime.** (correct)

   *Why:* '9 is not prime' is true, so it has a truth value. The question and command have none, and the opinion is not true or false in a fixed way.

2. What is the negation of 'The number $x$ is greater than 7'?

   A. $x$ is less than 7
   **B. $x$ is at most 7** (correct)
   C. $x$ is at least 7
   D. $x$ is 7

   *Why:* Anything that is not greater than 7 is 7 or less, so 'at most 7'. 'Less than 7' leaves out 7 itself.

3. Let $p$ be 'Tokyo is in Japan' (true) and $q$ be '$2+2=5$' (false). Which compound statement is true?

   A. $p\wedge q$
   B. $\neg p\vee q$
   **C. $p\vee q$** (correct)
   D. $\neg p\wedge\neg q$

   *Why:* T or F is true because at least one part is true. $p\wedge q$ is false since q is false. $\neg p\vee q$ is F or F, false.

4. For $p\wedge\neg q$, what are the truth values in the rows $(p,q)$ = TT, TF, FT, FF?

   **A. F, T, F, F** (correct)
   B. T, F, F, F
   C. F, T, T, T
   D. T, T, F, T

   *Why:* $\neg q$ is F, T, F, T. Then p and not q is true only when p is T and not q is T, which is the TF row.

5. Which is the negation of 'All the apples in the box are ripe'?

   A. No apple in the box is ripe
   **B. Some apple in the box is not ripe** (correct)
   C. All the apples in the box are not ripe
   D. Some apple in the box is ripe

   *Why:* One unripe apple makes 'all are ripe' false, so the negation is 'some apple is not ripe'. 'No apple is ripe' is too strong.

6. Which is the negation of 'The tea is hot or sweet'?

   A. The tea is not hot or not sweet
   **B. The tea is not hot and not sweet** (correct)
   C. The tea is cold or sour
   D. The tea is hot and not sweet

   *Why:* De Morgan: not (p or q) is not p and not q. The first option keeps or, which is wrong.

---

## 6.2 🔀 If-Then Statements and Their Relatives

*Name the parts of an if-then statement, write its converse, inverse and contrapositive, decide which are equivalent, and find a counterexample to a false claim.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 2.4 Truth Tables for the Conditional and Biconditional, https://openstax.org/books/contemporary-mathematics/pages/2-4-truth-tables-for-the-conditional-and-biconditional; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 2.5 Equivalent Statements, https://openstax.org/books/contemporary-mathematics/pages/2-5-equivalent-statements  

**Terms**

- **conditional statement**: An if-then statement 'if p, then q' that is false only when p is true and q is false.
- **hypothesis**: The 'if' part of a conditional, called p.
- **conclusion**: The 'then' part of a conditional, called q.
- **converse**: The statement made by swapping the hypothesis and conclusion: if q, then p.
- **inverse**: The statement made by negating both parts: if not p, then not q.
- **contrapositive**: The statement made by swapping and negating both parts: if not q, then not p; it is equivalent to the original.
- **counterexample**: A single case where the hypothesis is true and the conclusion is false, proving the statement false.

### If-then statements

A **conditional statement** has the form 'if $p$, then $q$'. The **hypothesis** is $p$, the 'if' part. The **conclusion** is $q$, the 'then' part.

Example: 'If it rains, then the ground is wet.' Hypothesis: it rains. Conclusion: the ground is wet.

A conditional is a promise. It is broken (false) only when $p$ is true and $q$ is false. In every other case it is true.

| $p$ | $q$ | if $p$ then $q$ |
|---|---|---|
| T | T | T |
| T | F | F |
| F | T | T |
| F | F | T |

When $p$ is false, the promise cannot be broken, so the conditional is true.

### Truth value of a conditional

Decide if 'If $3>5$, then $2+2=7$' is true.

1. Hypothesis $3>5$ is false.
2. Conclusion $2+2=7$ is false.
3. False then false: the promise is not broken, so the conditional is true.

Answer: true.

### Converse, inverse, contrapositive

Start with 'if $p$, then $q$'. Write $\neg p$ for 'not $p$' (the negation, which says the opposite).

1. **Converse:** swap the parts. If $q$, then $p$.
2. **Inverse:** negate both parts. If $\neg p$, then $\neg q$.
3. **Contrapositive:** swap and negate. If $\neg q$, then $\neg p$.

The contrapositive is always equivalent to the original: both are true or both are false. The converse and inverse are equivalent to each other, but not to the original.

### Writing all three forms

Original: 'If a shape is a square, then it has four sides.'

1. Converse: If a shape has four sides, then it is a square. (False: a rectangle.)
2. Inverse: If a shape is not a square, then it does not have four sides. (False: a rectangle.)
3. Contrapositive: If a shape does not have four sides, then it is not a square. (True, like the original.)

Answer: only the contrapositive matches the original.

### Counterexamples

A **counterexample** is one case where the hypothesis is true but the conclusion is false. One is enough to show a conditional is false. Many examples that work do not prove it true.

An 'all' statement, such as 'all $A$ are $B$', is the same as 'if it is $A$, then it is $B$'. A counterexample is one $A$ that is not $B$. The negation of 'all are' is 'some are not'.

Steps: 1. Find the hypothesis. 2. Pick an item that makes it true. 3. Check that the conclusion fails.

### Finding a counterexample

Claim: 'If a number is odd, then it is prime.'

1. Try 9. It is odd, so the hypothesis is true.
2. 9 = 3 × 3 is not prime, so the conclusion is false.

Answer: 9 is a counterexample, so the claim is false. (The number 7 does not help, since it fits both parts.)

### A store promise

A sign says: 'If you spend over $50, then shipping is free.' A customer spends $60 and pays for shipping. Hypothesis true, conclusion false: that customer is a counterexample, so the sign's promise is broken. A customer who spends $20 and pays for shipping breaks nothing, since the hypothesis is false.

### The four forms

| Form | Pattern | Equivalent to original? |
|---|---|---|
| Original | if $p$, then $q$ | yes |
| Converse | if $q$, then $p$ | no |
| Inverse | if $\neg p$, then $\neg q$ | no |
| Contrapositive | if $\neg q$, then $\neg p$ | yes |

### Common mistakes

- Thinking the converse means the same as the original. 'If it is a dog, it is an animal' is true, but 'if it is an animal, it is a dog' is false.
- Calling a conditional false when $p$ is false. It is true then.
- Negating only one part for the contrapositive. Swap and negate both.
- Using a case where the hypothesis is false as a counterexample. The hypothesis must be true.
- Trusting many examples as proof. One counterexample disproves; examples never prove.

### Remember

A conditional is false only when $p$ is true and $q$ is false, and one such case is a counterexample. Only the contrapositive always has the same truth value as the original.

### Recap

- 'If $p$, then $q$': $p$ is the hypothesis, $q$ the conclusion.
- It is false only for $p$ true, $q$ false.
- Converse: if $q$, then $p$. Inverse: if $\neg p$, then $\neg q$. Contrapositive: if $\neg q$, then $\neg p$.
- The contrapositive is equivalent to the original; converse and inverse are equivalent to each other.
- One counterexample proves a conditional or 'all' statement false.

### Check your understanding

1. In 'If a number ends in 0, then it is divisible by 5,' what is the conclusion?

   **A. It is divisible by 5** (correct)
   B. A number ends in 0
   C. A number is not divisible by 5
   D. A number ends in 5

   *Why:* The conclusion is the 'then' part: it is divisible by 5. The 'if' part, ending in 0, is the hypothesis, which is the tempting wrong choice.

2. Which conditional is false?

   A. If $2>5$, then $1=1$
   B. If $4$ is even, then $4+1$ is odd
   C. If $2>5$, then $1=2$
   **D. If $4$ is even, then $4+1$ is even** (correct)

   *Why:* The hypothesis '4 is even' is true, but 5 is not even, so the conclusion is false. That is the only true-then-false case. The option with false hypothesis and false conclusion is true.

3. What is the contrapositive of 'If it is a cat, then it is a mammal'?

   **A. If it is not a mammal, then it is not a cat** (correct)
   B. If it is a mammal, then it is a cat
   C. If it is not a cat, then it is not a mammal
   D. If it is not a mammal, then it is a cat

   *Why:* Swap the parts and negate both. The second option is the converse; the third is the inverse.

4. The original statement is true. Which statement must also be true?

   A. Its converse
   B. Its inverse
   **C. Its contrapositive** (correct)
   D. Both its converse and inverse

   *Why:* Only the contrapositive is equivalent to the original. The converse is tempting but can be false, such as 'if an animal is a mammal, it is a cat'.

5. Which number is a counterexample to 'If a number is a multiple of 3, then it is odd'?

   A. 9
   **B. 6** (correct)
   C. 7
   D. 10

   *Why:* 6 is a multiple of 3 (hypothesis true) and is even (conclusion false). 9 fits both parts, so it does not disprove the claim.

6. Which example shows 'All birds can fly' is false?

   A. A sparrow, which flies
   **B. A penguin, which cannot fly** (correct)
   C. A bat, which flies
   D. A dog, which cannot fly

   *Why:* A counterexample must be a bird that cannot fly. A penguin is one. A dog is not a bird, so the hypothesis fails.

---

## 6.3 🧠 Valid Arguments and Equivalent Statements

*Use truth tables and standard forms to decide whether a conclusion follows and whether two statements are equivalent, including arguments written in everyday words.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 2.5 Equivalent Statements, https://openstax.org/books/contemporary-mathematics/pages/2-5-equivalent-statements; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 2.7 Logical Arguments, https://openstax.org/books/contemporary-mathematics/pages/2-7-logical-arguments  

**Terms**

- **Equivalent statements**: Two statements that have the same truth value in every possible case.
- **Contrapositive**: For "if p, then q", the statement "if not q, then not p", which is always equivalent to the original.
- **De Morgan's laws**: The rules that $\sim(p\land q)$ is equivalent to $\sim p\lor\sim q$, and $\sim(p\lor q)$ is equivalent to $\sim p\land\sim q$.
- **Premise**: A statement in an argument that is assumed to be true.
- **Valid argument**: An argument whose conclusion must be true whenever all the premises are true.
- **Modus ponens**: The valid form: if p then q; p; therefore q.
- **Modus tollens**: The valid form: if p then q; not q; therefore not p.
- **Affirming the conclusion**: The invalid form: if p then q; q; therefore p.
- **Symbolic form**: An argument rewritten with letters for simple statements and symbols for not, and, or, and if-then.

### Equivalent statements

Two statements are **equivalent** if they have the same truth value in every case. To test this, build a truth table for both and compare their columns. If the columns match in every row, they are equivalent.

Some equivalences are worth knowing:
1. Contrapositive: $p\to q$ is equivalent to $\sim q\to\sim p$.
2. De Morgan: $\sim(p\land q)\equiv\sim p\lor\sim q$.
3. De Morgan: $\sim(p\lor q)\equiv\sim p\land\sim q$.
4. Conditional as "or": $p\to q\equiv\sim p\lor q$.

The converse ($q\to p$) and inverse ($\sim p\to\sim q$) are NOT equivalent to $p\to q$. They are equivalent to each other.

### Test an equivalence

Are $p\to q$ and $\sim p\lor q$ equivalent?
1. Row TT: $p\to q$ is T. $\sim p\lor q$ is F or T = T.
2. Row TF: $p\to q$ is F. $\sim p\lor q$ is F or F = F.
3. Row FT: $p\to q$ is T. $\sim p\lor q$ is T.
4. Row FF: $p\to q$ is T. $\sim p\lor q$ is T.
The columns match in all four rows, so they are equivalent.

### Valid arguments

An **argument** has premises (statements assumed true) and a conclusion. It is **valid** if the conclusion must be true whenever all premises are true. Validity is about the form of the reasoning, not whether the conclusion is true in real life.

Truth table test:
1. Write each premise and the conclusion as columns.
2. Find the rows where ALL premises are true.
3. If the conclusion is true in every such row, the argument is valid. If even one such row has a false conclusion, it is invalid.

An argument can have a true conclusion and still be invalid. It can also have a false conclusion and be valid, if a premise is false.

### Test an argument with a table

Premises: $p\to q$ and $q$. Conclusion: $p$. Is it valid?
1. Rows with both premises true: $q$ must be T. Row TT: $p\to q$ T, $q$ T. Row FT: $p\to q$ T, $q$ T.
2. In row TT the conclusion $p$ is T. In row FT the conclusion $p$ is F.
3. Row FT has true premises and a false conclusion.
The argument is invalid.

### Standard argument forms

Truth tables take time, so learn these forms:

**Valid**
- Modus ponens: $p\to q$, $p$, so $q$.
- Modus tollens: $p\to q$, $\sim q$, so $\sim p$.
- Chain (syllogism): $p\to q$, $q\to r$, so $p\to r$.
- Disjunctive: $p\lor q$, $\sim p$, so $q$.

**Invalid**
- Affirming the conclusion: $p\to q$, $q$, so $p$.
- Denying the hypothesis: $p\to q$, $\sim p$, so $\sim q$.

Match the argument to a form. If it fits a valid form, it is valid. If it fits an invalid form, it is invalid.

### Name the form

"If it rains, the game is cancelled. The game was not cancelled. So it did not rain."
1. Let $p$ = it rains, $q$ = the game is cancelled.
2. Premises: $p\to q$ and $\sim q$. Conclusion: $\sim p$.
3. This is modus tollens.
The argument is valid.

### Translating everyday arguments

To turn words into logic:
1. Find the simple statements (no connectives inside) and give each a letter.
2. Replace connectives: "not" is $\sim$, "and" and "but" are $\land$, "or" is $\lor$, "if... then" is $\to$.
3. Watch for disguised conditionals: "$q$ if $p$" means $p\to q$. "$p$ only if $q$" means $p\to q$. "Unless $p$, $q$" is often $\sim p\to q$.
4. Write the premises and conclusion, then match a form or test with a table.

Words like "therefore" and "so" signal the conclusion.

### Translate and judge

"I will pass only if I study. I passed. Therefore I studied."
1. Let $p$ = I pass, $q$ = I study.
2. "Only if" gives $p\to q$. Second premise: $p$. Conclusion: $q$.
3. This is modus ponens.
The argument is valid.

### Reading a store promise

A sign says: "If you spend $\$50$, shipping is free." Your friend got free shipping, so she says she must have spent $\$50$. Let $p$ = spend $\$50$, $q$ = free shipping. She uses $p\to q$ and $q$ to conclude $p$, which is affirming the conclusion. It is invalid, since a coupon could also give free shipping.

### Forms side by side

| Form | Premises | Conclusion | Valid? |
|---|---|---|---|
| Modus ponens | $p\to q$, $p$ | $q$ | Yes |
| Modus tollens | $p\to q$, $\sim q$ | $\sim p$ | Yes |
| Chain | $p\to q$, $q\to r$ | $p\to r$ | Yes |
| Affirming the conclusion | $p\to q$, $q$ | $p$ | No |
| Denying the hypothesis | $p\to q$, $\sim p$ | $\sim q$ | No |

### Common mistakes

- Calling an argument valid because the conclusion is true. Validity depends on the form, not on facts.
- Treating the converse or inverse as equivalent to $p\to q$. Only the contrapositive is.
- Distributing negation wrongly: $\sim(p\land q)$ is NOT $\sim p\land\sim q$. Change the connective too.
- Reading "$p$ only if $q$" as $q\to p$. It is $p\to q$.
- Checking all rows of a validity table. Only rows where every premise is true matter.

### Remember

Equivalent statements match in every row of a truth table, and the contrapositive and De Morgan's laws give equivalences. An argument is valid only if true premises force a true conclusion, whatever the real-world facts are.

### Recap

- Equivalent statements have identical truth tables.
- $p\to q\equiv\sim q\to\sim p\equiv\sim p\lor q$.
- De Morgan's laws swap and/or when negating.
- Valid means true premises always give a true conclusion.
- Modus ponens, modus tollens, and chains are valid.
- Affirming the conclusion and denying the hypothesis are invalid.
- Translate by naming simple statements and finding the connectives.

### Check your understanding

1. Which statement is equivalent to "It is not true that I have a cat and a dog"?

   **A. I have no cat or I have no dog** (correct)
   B. I have no cat and I have no dog
   C. I have a cat or I have a dog
   D. I have a cat and I have no dog

   *Why:* By De Morgan, $\sim(p\land q)\equiv\sim p\lor\sim q$. The "and" becomes "or". The second option keeps "and", which is too strong.

2. An argument has true premises, a true conclusion, and a form in which some row has true premises and a false conclusion. What is true of it?

   **A. It is invalid despite the true conclusion** (correct)
   B. It is valid because the conclusion is true
   C. It is valid because the premises are true
   D. It is invalid because the premises are true

   *Why:* A row with true premises and a false conclusion shows the form is invalid. A true conclusion in real life does not make the form valid.

3. "If I miss the bus, I am late. I am late. So I missed the bus." What is this argument?

   **A. Invalid, affirming the conclusion** (correct)
   B. Valid, modus ponens
   C. Valid, modus tollens
   D. Invalid, denying the hypothesis

   *Why:* It has $p\to q$, $q$, so $p$. That is affirming the conclusion, which is invalid because I could be late for another reason.

4. "You get a refund only if you have a receipt." With $r$ = refund and $s$ = receipt, which is the symbolic form?

   **A. $r\to s$** (correct)
   B. $s\to r$
   C. $r\land s$
   D. $\sim r\to\sim s$

   *Why:* "$p$ only if $q$" means $p\to q$, so $r\to s$. The option $s\to r$ is the converse and says a receipt guarantees a refund.

5. Premises: "If it is a square, it has four sides." "This shape does not have four sides." Which conclusion must follow?

   **A. It is not a square** (correct)
   B. It is a square
   C. It has four sides
   D. Nothing follows

   *Why:* This is modus tollens: $p\to q$, $\sim q$, so $\sim p$. Nothing-follows is tempting but the contrapositive forces the conclusion.

---

## 6.4 🔵 Sets, Subsets, and Venn Diagrams

*Describe sets, decide if they are subsets, equal or disjoint, and read or choose the right Venn diagram.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 1.1 Basic Set Concepts, https://openstax.org/books/contemporary-mathematics/pages/1-1-basic-set-concepts; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 1.2 Subsets, https://openstax.org/books/contemporary-mathematics/pages/1-2-subsets; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 1.3 Understanding Venn Diagrams, https://openstax.org/books/contemporary-mathematics/pages/1-3-understanding-venn-diagrams  

**Terms**

- **Set**: A collection of items, called elements, written inside braces.
- **Element**: An item that belongs to a set, shown with the symbol $\in$.
- **Empty set**: The set with no elements, written $\{\}$ or $\varnothing$.
- **Subset**: Set A is a subset of B, written $A \subseteq B$, if every element of A is also in B.
- **Equal sets**: Sets that have exactly the same elements, in any order.
- **Disjoint sets**: Sets that have no elements in common.
- **Venn diagram**: A picture of circles inside a rectangle that shows how sets relate.

### Sets and set notation

A **set** is a collection of items. The items are called **elements**. We write a set inside braces $\{\ \}$.

There are two ways to write a set:
1. **Roster form** lists the elements: $A=\{2,4,6,8\}$.
2. **Description form** says a rule: $A=\{\text{even numbers from 2 to 8}\}$.

The symbol $\in$ means "is an element of". So $4\in A$ and $5\notin A$. Order does not matter, and repeats are not counted: $\{1,2,2,3\}$ is the same as $\{3,1,2\}$.

The **empty set** has no elements. It is written $\{\}$ or $\varnothing$. Do not write $\{\varnothing\}$, because that set has one element.

### Subsets and equal sets

Set A is a **subset** of B, written $A\subseteq B$, if every element of A is also in B.

To check:
1. Take each element of A.
2. See if it is in B.
3. If all are in B, A is a subset. One miss means it is not.

Every set is a subset of itself, and the empty set is a subset of every set. A **proper subset** ($A\subset B$) is a subset that is not equal to B.

Two sets are **equal** if they have exactly the same elements. Equal means $A\subseteq B$ and $B\subseteq A$.

A set with $n$ elements has $2^n$ subsets. To list them, go by size: none, one element, two elements, and so on.

### Listing subsets

List all subsets of $\{a,b,c\}$.

1. Size 0: $\{\}$.
2. Size 1: $\{a\},\{b\},\{c\}$.
3. Size 2: $\{a,b\},\{a,c\},\{b,c\}$.
4. Size 3: $\{a,b,c\}$.

Count: $1+3+3+1=8=2^3$. There are 8 subsets. On the TI-30XS, press 2, then the $x^y$ key (^), then 3, then enter, to check 8.

### Disjoint sets

Two sets are **disjoint** if they have no element in common.

1. Take the elements of the first set.
2. Look for any of them in the second set.
3. If none appear, the sets are disjoint. If even one is shared, they are not.

For described sets, think about whether any item could be in both. Odd numbers and even numbers are disjoint. The empty set is disjoint from every set.

### Testing relationships

Let $A=\{1,3,5\}$, $B=\{1,2,3,4,5\}$, $C=\{6,7\}$, $D=\{5,3,1\}$.

- $A\subseteq B$? 1, 3, 5 are all in B. Yes.
- $B\subseteq A$? 2 is not in A. No.
- $A=D$? Same elements, order ignored. Yes.
- $A$ and $C$ disjoint? No shared element. Yes.
- $B$ and $C$ disjoint? Yes, B has no 6 or 7.

### Venn diagrams

A **Venn diagram** uses a rectangle for all items being considered (the universal set) and circles for sets. The picture shows the relationship:

1. **Subset:** the circle for A is drawn fully inside the circle for B.
2. **Overlap:** two circles cross. The shared region holds the common elements.
3. **Disjoint:** two circles are apart and do not touch.
4. **Equal sets:** one circle serves for both, since they hold the same elements.

To read a diagram, ask whether one circle sits inside another (subset), whether they touch (overlap), or whether they are separate (disjoint). To draw one from words, "all dogs are animals" gives dogs inside animals; "no cats are dogs" gives separate circles; "some students work" gives overlapping circles.

### Choosing the diagram

Which diagram fits: $P=$ {squares}, $Q=$ {rectangles}, $R=$ {circles}?

1. Every square is a rectangle, so $P\subseteq Q$: P inside Q.
2. No circle is a rectangle, so R is disjoint from Q.
3. R is also disjoint from P.

Draw P inside Q, and R as a separate circle outside Q.

### Course sign-ups

A gym offers yoga $Y=\{\text{Ana, Ben, Cy}\}$ and boxing $B=\{\text{Dee, Eli}\}$. No name appears in both, so the groups are disjoint, and the room-booking diagram uses separate circles. If Ben also joined boxing, the circles would overlap at Ben.

### Relationships side by side

| Relationship | Meaning | Venn picture |
|---|---|---|
| Subset $A\subseteq B$ | All of A is in B | A circle inside B |
| Equal $A=B$ | Same elements | One circle |
| Overlapping | Some shared, some not | Circles cross |
| Disjoint | Nothing shared | Circles apart |

### Common mistakes

- **Thinking order or repeats matter.** $\{1,2\}=\{2,1,1\}$. Compare elements only.
- **Mixing up $\in$ and $\subseteq$.** $\in$ links an element to a set; $\subseteq$ links two sets. $2\in\{1,2\}$ but $\{2\}\subseteq\{1,2\}$.
- **Forgetting $\{\}$ and the set itself when listing subsets.** Both always count.
- **Calling overlapping sets disjoint** when they share just one element.
- **Writing $\{\varnothing\}$ for the empty set.** It has one element.

### Remember

Subset means every element of A is in B; disjoint means no element is shared. Venn circles show these: inside, crossing, or apart.

### Recap

- A set is written in braces by listing or describing; $\in$ marks elements.
- The empty set has no elements.
- $A\subseteq B$ if all of A is in B; equal sets have the same elements.
- A set with $n$ elements has $2^n$ subsets.
- Disjoint sets share nothing.
- Venn diagrams: nested for subset, crossing for overlap, apart for disjoint.

### Check your understanding

1. Let $A=\{2,4,6,8\}$. Which statement is true?

   **A. $4\in A$** (correct)
   B. $\{4\}\in A$
   C. $5\in A$
   D. $A=\{4\}$

   *Why:* 4 is listed in A, so $4\in A$. The set $\{4\}$ is not an element of A, so the second option is wrong.

2. How many subsets does $\{x,y,z,w\}$ have?

   A. 8
   **B. 16** (correct)
   C. 4
   D. 15

   *Why:* A set with 4 elements has $2^4=16$ subsets, including $\{\}$ and the set itself. 15 leaves out one of these.

3. Let $A=\{1,2,3\}$ and $B=\{3,2,1,1\}$. Which describes A and B?

   A. A is a proper subset of B
   B. They are disjoint
   **C. They are equal** (correct)
   D. B is a proper subset of A

   *Why:* Both have exactly the elements 1, 2, 3. Order and repeats do not matter, so they are equal.

4. Which pair of sets is disjoint?

   A. $\{1,2,3\}$ and $\{3,4,5\}$
   B. $\{a,b\}$ and $\{b,c\}$
   C. even numbers and multiples of 3
   **D. $\{1,3,5\}$ and $\{2,4,6\}$** (correct)

   *Why:* The odd and even lists share nothing. The first pair shares 3, and 6 is in both of the described sets.

5. All nurses are healthcare workers. Which Venn diagram shows this?

   A. Two separate circles
   B. Two circles that cross
   **C. Nurses circle inside the healthcare workers circle** (correct)
   D. Healthcare workers circle inside the nurses circle

   *Why:* Every nurse is a healthcare worker, so nurses is a subset and is drawn inside. The reverse is false, since not every healthcare worker is a nurse.

---

## 6.5 🔵 Union, Intersection and Complement of Sets

*Combine sets with union, intersection and complement, and shade or read the matching Venn diagram regions.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 1.4 Set Operations with Two Sets, https://openstax.org/books/contemporary-mathematics/pages/1-4-set-operations-with-two-sets  
Hand corrections: 1 (wording said the opposite)

**Terms**

- **Union**: The union $A \cup B$ is the set of elements that are in A, in B, or in both.
- **Intersection**: The intersection $A \cap B$ is the set of elements that are in both A and B.
- **Universal set**: The universal set $U$ is the set of all elements being considered in a problem.
- **Complement**: The complement $A'$ is the set of elements in $U$ that are not in A.
- **Venn region**: A part of a Venn diagram, such as the overlap of two circles, that stands for a set expression.

### Union and intersection

A set is a collection of items, written in braces like $\{1,2,3\}$. The **union** $A \cup B$ means "A or B": put every element from either set together. Write each element only once.

The **intersection** $A \cap B$ means "A and B": keep only the elements that appear in both sets. If nothing is shared, the intersection is empty, written $\emptyset$.

Steps for listed sets:
1. Write out both sets.
2. For union, list everything from both, no repeats.
3. For intersection, list only the shared elements.

For sets in words, think of the rule. If A is students who take math and B is students who take art, then $A \cup B$ is students taking math or art (or both), and $A \cap B$ is students taking both.

### Union and intersection

Let $A=\{1,2,3,4,5\}$ and $B=\{4,5,6,7\}$.

1. Union: combine all, no repeats: $A \cup B=\{1,2,3,4,5,6,7\}$.
2. Intersection: shared elements are 4 and 5: $A \cap B=\{4,5\}$.

Answer: union is $\{1,2,3,4,5,6,7\}$, intersection is $\{4,5\}$.

### Complement

The **universal set** $U$ is everything we are talking about in the problem. The **complement** of A, written $A'$, is everything in $U$ that is not in A.

Steps:
1. Write out $U$.
2. Cross out the elements that are in A.
3. What is left is $A'$.

In words: if $U$ is all employees and A is employees who work full time, then $A'$ is employees who do not work full time. Always use the universal set given. A complement changes if $U$ changes.

### Complement

Let $U=\{1,2,3,4,5,6,7,8\}$ and $A=\{2,4,6,8\}$.

1. Start with $U$.
2. Remove 2, 4, 6, 8.
3. Left: 1, 3, 5, 7.

Answer: $A'=\{1,3,5,7\}$.

### Combining several operations

Expressions can mix operations, like $(A \cup B)'$. Work in this order:
1. Do what is in parentheses first.
2. Then apply any complement to that result.
3. A complement mark right after a single letter, as in $A'$, applies to that letter only. So $A' \cap B$ means: find $A'$ first, then intersect with B.

Write each intermediate set down so you do not lose track.

### Several operations

Let $U=\{1,2,3,4,5,6,7,8\}$, $A=\{1,2,3,4\}$, $B=\{3,4,5,6\}$. Find $(A \cup B)'$ and $A' \cap B$.

1. $A \cup B=\{1,2,3,4,5,6\}$.
2. Complement: $(A \cup B)'=\{7,8\}$.
3. $A'=\{5,6,7,8\}$.
4. $A' \cap B$: shared with $\{3,4,5,6\}$ gives $\{5,6\}$.

Answer: $\{7,8\}$ and $\{5,6\}$.

### Shading and reading Venn regions

A Venn diagram is a rectangle for $U$ with overlapping circles for sets. In a two-circle diagram there are four regions: only A, both (the overlap), only B, and outside both.

- $A \cup B$: both circles entirely.
- $A \cap B$: only the overlap.
- $A'$: everything outside circle A, including the part of B not in A.
- $(A \cup B)'$: only the area outside both circles.

For three circles A, B, C there are eight regions. Build the shading step by step: shade each part of the expression separately, then combine. For union, shade what is in either shading. For intersection, keep only the area shaded in both. For $A \cap (B \cup C)$, shade B and C together, then keep only the part inside A.

### Reading a region

Which region is $A' \cap B$ in a two-circle diagram?

1. $A'$ is everything outside circle A.
2. B is the whole circle B.
3. The area in both is the part of B outside A.

Answer: the "only B" crescent, the part of circle B that does not overlap A. This is the same set as $B$ minus $A$.

### Survey results

A gym surveys 100 members. Let A be members who use the pool and B be members who take classes. If 30 use the pool, 40 take classes and 10 do both, then $A \cup B$ has $30+40-10=60$ members. The members who do neither are $(A \cup B)'$, which is $100-60=40$ members.

### Operations side by side

| Symbol | Word | Meaning | Venn region |
|---|---|---|---|
| $A \cup B$ | or | in A or B or both | both circles |
| $A \cap B$ | and | in both A and B | overlap |
| $A'$ | not | in $U$ but not in A | outside circle A |
| $(A \cup B)'$ | neither | in neither set | outside both circles |

### Common mistakes

- Mixing up the symbols $\cup$ and $\cap$. Remember $\cup$ looks like a cup that holds everything: union.
- Listing repeated elements in a union. Write each element once.
- Forgetting $U$ when finding a complement. Elements not in A but also not in $U$ do not count.
- Taking $(A \cup B)'$ as $A' \cup B'$. Work the parentheses first. These are usually different sets.
- Shading only the outside of A for $A'$ but leaving out part of circle B. $A'$ includes all of B that is outside A.
- Reading "or" as "only one". In math, "or" includes both.

### Key idea

Union means "or" (everything combined), intersection means "and" (only the shared part), and complement means "not in the set" within $U$. Do parentheses first, then the complement, and build Venn shading one piece at a time.

### Summary

- $A \cup B$ holds elements in A or B or both; list each once.
- $A \cap B$ holds elements in both.
- $A'$ is everything in $U$ not in A.
- In combined expressions, work parentheses first and write each step.
- In Venn diagrams, shade each part, then combine: union adds shading, intersection keeps overlap of shadings.
- Sets in words follow the same rules: or, and, not.

### Check your understanding

1. Let $A=\{2,4,6,8\}$ and $B=\{4,8,12\}$. What is $A \cap B$?

   **A. $\{4,8\}$** (correct)
   B. $\{2,4,6,8,12\}$
   C. $\{2,6,12\}$
   D. $\{4,4,8,8\}$

   *Why:* The intersection keeps only elements in both sets: 4 and 8. The tempting option $\{2,4,6,8,12\}$ is the union.

2. Let $U=\{1,2,3,4,5,6,7,8,9\}$ and $A=\{1,3,5,7,9\}$. What is $A'$?

   **A. $\{2,4,6,8\}$** (correct)
   B. $\{1,3,5,7,9\}$
   C. $\{2,4,6,8,10\}$
   D. $\{1,2,3,4,5,6,7,8,9\}$

   *Why:* The complement is what is in $U$ but not in A: 2, 4, 6, 8. Including 10 is wrong because 10 is not in $U$.

3. Let $U=\{1,2,3,4,5,6\}$, $A=\{1,2,3\}$, $B=\{3,4\}$. What is $(A \cup B)'$?

   **A. $\{5,6\}$** (correct)
   B. $\{1,2,4,5,6\}$
   C. $\{3\}$
   D. $\{4,5,6\}$

   *Why:* $A \cup B=\{1,2,3,4\}$, so its complement in $U$ is $\{5,6\}$. The option $\{4,5,6\}$ is $A'$ alone, which ignores B.

4. Of 50 students, 20 take French (F) and 15 take Spanish (S), with 5 taking both. How many students are in $(F \cup S)'$?

   **A. $20$** (correct)
   B. $10$
   C. $15$
   D. $30$

   *Why:* $F \cup S$ has $20+15-5=30$ students, so $(F \cup S)'$ has $50-30=20$. Choosing 15 comes from forgetting to subtract the overlap: the union would be 35, and 50 - 35 = 15.

5. In a two-circle Venn diagram of A and B, which region is $A' \cap B$?

   **A. The part of B outside A** (correct)
   B. The part of A outside B
   C. Everything outside both circles
   D. The overlap of A and B

   *Why:* $A'$ is everything outside A, and intersecting it with B leaves the part of B that is not in A. The overlap is $A \cap B$, which is inside A.

6. In a three-circle Venn diagram, which region is $A \cap (B \cup C)$?

   **A. The parts of A that lie inside B or C** (correct)
   B. All of A, B and C
   C. The part where all three circles overlap only
   D. The parts of B and C outside A

   *Why:* $B \cup C$ covers both circles B and C. Keeping only what is also in A leaves the parts of A that touch B or C, which includes the triple overlap. The triple overlap alone is too small.

---

## 6.6 🔵 Counting with Venn Diagrams

*You will be able to fill in two- and three-circle Venn diagrams from partial counts and answer survey questions such as how many chose one option but not another.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 1.4 Set Operations with Two Sets, https://openstax.org/books/contemporary-mathematics/pages/1-4-set-operations-with-two-sets; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 1.5 Set Operations with Three Sets, https://openstax.org/books/contemporary-mathematics/pages/1-5-set-operations-with-three-sets  
Hand corrections: 2 (the 8 who buy neither are not reached either; garbled explanation)

**Terms**

- **Universal set**: The whole group of people or things being counted, including those in no circle.
- **Intersection**: The overlap of two sets: the items that are in both sets.
- **Only region**: The part of one circle that is outside every other circle.
- **Union**: All items that are in at least one of the sets.
- **Center region**: The part of a three-circle diagram where all three circles overlap.
- **Exactly two region**: The part where two circles overlap but the third circle does not.

### Two circles: fill the overlap first

A **Venn diagram** uses circles inside a box. The box is the **universal set**: everyone being counted. Each circle is one group. The **overlap** (intersection) holds people in both groups.

A circle total, like "40 like tea", counts the overlap too. So it is split into two parts: the overlap and the tea-only part.

Steps:
1. Write the overlap count first (the "both" number).
2. Only A = total A − both. Only B = total B − both.
3. Outside = total in the box − (only A + both + only B).
4. Read the region the question asks for.

### Two-circle survey

A survey of 100 people: 60 own a car, 45 own a bike, 25 own both. How many own a car but not a bike? How many own neither?

1. Both = 25.
2. Car only = $60-25=35$.
3. Bike only = $45-25=20$.
4. Inside circles = $35+25+20=80$.
5. Neither = $100-80=20$.

Answer: 35 own a car but not a bike; 20 own neither.

### Three circles: start in the center

With three groups A, B, C, the diagram has 8 regions: the center (all three), three "exactly two" regions, three "only one" regions, and the outside.

Steps:
1. Fill the center (in all three) first.
2. For each pair, exactly-two = pair total − center.
3. For each circle, only = circle total − center − the two exactly-two parts in that circle.
4. Outside = box total − everything inside the circles.
5. Check: all eight regions must add to the box total, and each circle must add to its given total.

### Three-circle survey

Of 80 students, 30 take Math (M), 28 take Art (A), 25 take Music (U). 10 take M and A, 8 take M and U, 6 take A and U, and 4 take all three. How many take Math only? How many take none?

1. Center = 4.
2. M and A only = $10-4=6$. M and U only = $8-4=4$. A and U only = $6-4=2$.
3. Math only = $30-4-6-4=16$.
4. Art only = $28-4-6-2=16$.
5. Music only = $25-4-4-2=15$.
6. Inside = $16+16+15+6+4+2+4=63$.
7. None = $80-63=17$.

Answer: 16 take Math only; 17 take none.

### Planning a store survey

A shop asks 50 customers if they buy coffee, tea, or both. 30 buy coffee, 25 buy tea, and 8 buy neither. Customers buying something = $50-8=42$. Both = $30+25-42=13$. So coffee only is $30-13=17$. The shop learns that 17 customers buy coffee but not tea.

### Where each number goes

| Region | How to find it |
|---|---|
| Both (two circles) | Given, or total A + total B − union |
| A only | Total A − both |
| Exactly two (three circles) | Pair total − center |
| One only (three circles) | Circle total − center − its two exactly-two parts |
| Outside | Box total − all inside circle regions |

### Common mistakes

- Writing a circle total in its only-part. The total includes the overlap, so subtract the overlap.
- Subtracting only the pair total from a circle in three-circle problems. You must also remove the center; pair totals include the center.
- Forgetting the outside region. Subtract from the box total.
- Starting with the outside or only parts. Start from the center and work outward.
- Skipping the check. Add all regions and compare to the total.

### Remember

Fill the innermost overlap first, then subtract outward, since every total includes the overlaps inside it. Finish by checking that all regions add to the total.

### Recap

- Two circles: both first, then only parts, then outside.
- Only A = total A − both.
- Three circles: center, then exactly-two parts, then only parts, then outside.
- Exactly two = pair total − center.
- Check that the regions add to the whole group.

### Check your understanding

1. Of 70 people, 40 like soup, 30 like salad, and 12 like both. How many like soup but not salad?

   **A. 28** (correct)
   B. 18
   C. 40
   D. 52

   *Why:* Soup only = 40 − 12 = 28. Choosing 40 ignores that the soup total includes the 12 who like both.

2. In a group of 60, 35 play chess and 25 play checkers. 10 play both. How many play neither?

   **A. 10** (correct)
   B. 20
   C. 25
   D. 30

   *Why:* Union = 35 + 25 − 10 = 50, so neither = 60 − 50 = 10. Answering 20 comes from using 40 for the union, subtracting the 10 who play both twice.

3. In a survey, 20 like A, 6 like A and B, 5 like A and C, and 2 like all three. How many like A only if no other limits apply?

   **A. 11** (correct)
   B. 9
   C. 13
   D. 7

   *Why:* A and B only = 4, A and C only = 3, center = 2. A only = 20 − 2 − 4 − 3 = 11. Choosing 9 subtracts 6 and 5 but adds back nothing for the center: 20−11=9.

4. Of 50 people, 15 have cats only, 10 have dogs only, 5 have birds only, 6 have exactly cats and dogs, 3 have exactly cats and birds, 2 have exactly dogs and birds, and 4 have all three. How many have none?

   **A. 5** (correct)
   B. 9
   C. 4
   D. 1

   *Why:* Inside = 15+10+5+6+3+2+4 = 45, so none = 50 − 45 = 5. Leaving out the center 4 gives 9.

---

## 7.1 🔢 Sorting Numbers: Integers to Real Numbers

*Classify a number as natural, whole, integer, rational, irrational or real, and judge statements about these groups.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 3.2 The Integers, https://openstax.org/books/contemporary-mathematics/pages/3-2-the-integers; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 3.4 Rational Numbers, https://openstax.org/books/contemporary-mathematics/pages/3-4-rational-numbers; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 3.5 Irrational Numbers, https://openstax.org/books/contemporary-mathematics/pages/3-5-irrational-numbers; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 3.6 Real Numbers, https://openstax.org/books/contemporary-mathematics/pages/3-6-real-numbers  
Hand corrections: 1 (TI-30XS: square root is 2nd + x^2)

**Terms**

- **Natural numbers**: The counting numbers 1, 2, 3, and so on.
- **Whole numbers**: The natural numbers together with 0.
- **Integers**: The whole numbers and their negatives: ..., -2, -1, 0, 1, 2, ...
- **Rational number**: A number that can be written as a fraction $\frac{a}{b}$ of two integers with $b\neq 0$.
- **Irrational number**: A real number that cannot be written as a fraction; its decimal never ends and never repeats.
- **Real numbers**: All rational and irrational numbers together; every point on the number line.
- **Counterexample**: One example that shows a statement is false.

### The families of numbers

Numbers are sorted into groups, and each group sits inside a bigger one.

1. **Natural numbers**: 1, 2, 3, ... (counting numbers).
2. **Whole numbers**: 0, 1, 2, 3, ... (natural numbers plus 0).
3. **Integers**: ..., -2, -1, 0, 1, 2, ... (whole numbers plus their negatives).
4. **Rational numbers**: any number that can be written as $\frac{a}{b}$ with $a$ and $b$ integers and $b\neq 0$.
5. **Irrational numbers**: real numbers that cannot be written that way.
6. **Real numbers**: all rational and irrational numbers.

The groups are nested: natural $\subset$ whole $\subset$ integers $\subset$ rational $\subset$ real. Irrational numbers are also real, but they are outside the rational group. No number is both rational and irrational.

### Rational or irrational: look at the decimal

A rational number has a decimal that either **ends** (terminates) or **repeats** forever in a pattern. Examples: $\frac{1}{4}=0.25$ (ends), $\frac{1}{3}=0.333\ldots$ (repeats), $-7 = \frac{-7}{1}$.

An irrational number has a decimal that **never ends and never repeats**. Examples: $\pi = 3.14159\ldots$ and $\sqrt{2}=1.41421\ldots$

To classify a number:
1. Is it a fraction of integers, or a decimal that ends or repeats? Then it is rational.
2. Is it the square root of a perfect square (like $\sqrt{49}=7$)? Then it is a whole number, so rational.
3. Is it the square root of a positive integer that is not a perfect square (like $\sqrt{5}$)? Then it is irrational.
4. Is it $\pi$? Irrational.

Watch out: $0.121212\ldots$ repeats, so it is rational. A decimal like $0.101001000100001\ldots$ has a growing pattern that never repeats, so it is irrational.

### Classify each number

Classify $-3$, $0.75$, $\sqrt{36}$, $\sqrt{10}$, $0.\overline{27}$.

1. $-3$ is an integer. It is also rational and real, but not whole or natural.
2. $0.75$ ends, so it equals $\frac{3}{4}$: rational, not an integer.
3. $\sqrt{36}=6$: natural, whole, integer, rational and real.
4. $\sqrt{10}$: 10 is not a perfect square, so it is irrational (and real).
5. $0.\overline{27}$ repeats, so it is rational.

On the TI-30XS, press 2nd then $x^2$ (the $\sqrt{}$ key), then 36, then ENTER to see 6. For $\sqrt{10}$ you get 3.162277..., which is only an approximation of an endless decimal.

### Judging statements about number groups

Statements often say "every", "some" or "no". Use the nested sets.

1. To show "every" statement is true, check that the group fits inside the other (for example, every integer is rational because $5=\frac{5}{1}$).
2. To show a statement is false, find one **counterexample**. "Every rational number is an integer" is false because $\frac{1}{2}$ is rational but not an integer.
3. "Some" statements need only one example that works.

A calculator shows only a few digits, so do not decide from the screen. A decimal that looks like it ends may be cut off.

### Test a statement

Is this true? "The sum of two irrational numbers is always irrational."

1. Try $\sqrt{2}$ and $-\sqrt{2}$, both irrational.
2. Their sum is $0$, which is rational.
3. This one counterexample shows the statement is false.

### Measuring a circle

A worker cuts a round table top with diameter 2 ft. The edge length is $2\pi$ ft. Since $\pi$ is irrational, the exact length can never be written as a fraction or finished decimal. The worker uses $3.14$ or $\frac{22}{7}$, both rational approximations, which is close enough for cutting.

### Number groups side by side

| Group | Examples | Not in the group |
|---|---|---|
| Natural | 1, 7, 50 | 0, -2, 0.5 |
| Whole | 0, 4 | -3, 1/2 |
| Integer | -5, 0, 8 | 2.5 |
| Rational | 1/2, -0.3, $0.\overline{6}$, 9 | $\sqrt{3}$, $\pi$ |
| Irrational | $\sqrt{2}$, $\pi$ | 0.5, $\sqrt{16}$ |
| Real | all of the above | $\sqrt{-4}$ |

### Common mistakes

- **Calling every square root irrational.** $\sqrt{25}=5$ is rational. Only roots of non-perfect squares are irrational.
- **Thinking a long decimal is irrational.** $0.123123123\ldots$ repeats, so it is rational. Look for a repeat or an end.
- **Thinking fractions are not real or not rational when they are negative.** $-\frac{2}{3}$ is rational.
- **Treating $\frac{22}{7}$ as equal to $\pi$.** It is only a close rational approximation.
- **Using the calculator screen to decide.** It rounds. Use the rules.
- **Saying a number is in only one group.** 6 is natural, whole, integer, rational and real.

### Remember

The sets are nested: natural, whole, integers, rational, real, with irrational numbers as the real numbers left over. A decimal that ends or repeats is rational; one that never ends or repeats is irrational. One counterexample disproves an "every" statement.

### Recap

- Natural: 1, 2, 3...; whole adds 0; integers add negatives.
- Rational numbers are fractions of integers; decimals end or repeat.
- Irrational numbers (like $\pi$, $\sqrt{2}$) never end or repeat.
- $\sqrt{}$ of a perfect square is rational; of a non-perfect square is irrational.
- Rational and irrational together make the real numbers.
- Test statements with examples and counterexamples.

### Check your understanding

1. Which group is the smallest one that contains $-8$?

   **A. Integers** (correct)
   B. Whole numbers
   C. Natural numbers
   D. Irrational numbers

   *Why:* $-8$ is a negative whole-number value, so it is an integer. Whole and natural numbers do not include negatives, so they are too small; and it is not irrational.

2. Which of these numbers is irrational?

   **A. $\sqrt{20}$** (correct)
   B. $\sqrt{25}$
   C. $0.\overline{45}$
   D. $-\frac{7}{3}$

   *Why:* 20 is not a perfect square, so $\sqrt{20}$ never ends or repeats. $\sqrt{25}=5$ is rational, and the other two are a repeating decimal and a fraction.

3. Which decimal is rational?

   **A. $0.2323\ldots$ (the 23 repeats forever)** (correct)
   B. $3.14159265\ldots$ (the digits of $\pi$)
   C. $1.41421356\ldots$ (the digits of $\sqrt{2}$)
   D. $0.1010010001\ldots$ (one more zero each time)

   *Why:* The block 23 repeats, so it equals $\frac{23}{99}$. The others never repeat, so they are irrational.

4. Which statement is true?

   **A. Every integer is a rational number.** (correct)
   B. Every rational number is an integer.
   C. Some irrational numbers are rational.
   D. Every real number is rational.

   *Why:* An integer $n$ equals $\frac{n}{1}$, so it is rational. The statement that every rational is an integer fails for $\frac{1}{2}$.

5. Which number is a counterexample to "Every real number is a fraction of two integers"?

   **A. $\pi$** (correct)
   B. $0.75$
   C. $-4$
   D. $\sqrt{49}$

   *Why:* $\pi$ is real but irrational, so it is not a fraction of integers. The others are $\frac{3}{4}$, $\frac{-4}{1}$ and $7$.

---

## 7.2 🧮 Properties and Results of Real Number Operations

*Use the field properties and the order of operations to work with real numbers, and decide whether a sum, difference, product or quotient is rational or irrational.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 3.3 Order of Operations, https://openstax.org/books/contemporary-mathematics/pages/3-3-order-of-operations; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 3.6 Real Numbers, https://openstax.org/books/contemporary-mathematics/pages/3-6-real-numbers  
Hand corrections: 5 (reasoning was wrong; wrong options matched no real mistake; misconceptions matched to their options; matches the corrected options; ...)

**Terms**

- **Commutative property**: Changing the order of two numbers being added or multiplied does not change the result.
- **Associative property**: Changing how numbers are grouped in a sum or a product does not change the result.
- **Distributive property**: Multiplying a sum by a number gives the same result as multiplying each part and adding, so $a(b+c)=ab+ac$.
- **Identity element**: The number that leaves another number unchanged: 0 for addition and 1 for multiplication.
- **Inverse element**: The number that combines with $a$ to give the identity: $-a$ for addition and $1/a$ for multiplication (when $a\neq 0$).
- **Order of operations**: The agreed order for evaluating an expression: parentheses, exponents, multiplication and division left to right, then addition and subtraction left to right.
- **Rational number**: A number that can be written as a fraction of two integers with a nonzero denominator, such as $3/4$ or $-5$.
- **Irrational number**: A real number that cannot be written as a fraction of integers, such as $\sqrt{2}$ or $\pi$.

### Field properties

These properties describe how real-number arithmetic always behaves. They are true for any real numbers $a$, $b$, $c$.

1. Commutative: $a+b=b+a$ and $ab=ba$. (Order does not matter.)
2. Associative: $(a+b)+c=a+(b+c)$ and $(ab)c=a(bc)$. (Grouping does not matter.)
3. Distributive: $a(b+c)=ab+ac$. (Multiplication spreads over addition.)
4. Identity: $a+0=a$ and $a\cdot 1=a$.
5. Inverse: $a+(-a)=0$ and $a\cdot\frac{1}{a}=1$ for $a\neq 0$.

Subtraction and division are not commutative or associative. For example, $5-3\neq 3-5$ and $8\div 4\neq 4\div 8$.

### Using the properties to compute

Compute $7\cdot 98 + 7\cdot 2$ quickly.

1. Spot the common factor 7.
2. Distributive property backwards: $7(98+2)$.
3. Add inside: $7\cdot 100$.
4. Multiply: $700$.

Answer: $700$.

### Order of operations

When an expression has several operations, follow this order.

1. Parentheses (and other grouping, such as the top of a fraction).
2. Exponents.
3. Multiplication and division, working left to right.
4. Addition and subtraction, working left to right.

Multiplication does not come before division. They share one level, so you go left to right. The same is true for addition and subtraction.

On the TI-30XS, type the expression as written and use the parentheses keys when needed. The calculator follows the same order.

### Evaluate with several operations

Evaluate $12-3\cdot(4-2)^2\div 6$.

1. Parentheses: $4-2=2$, giving $12-3\cdot 2^2\div 6$.
2. Exponent: $2^2=4$, giving $12-3\cdot 4\div 6$.
3. Multiply and divide left to right: $3\cdot 4=12$, then $12\div 6=2$.
4. Subtract: $12-2=10$.

Answer: $10$. On the calculator, press 12 - 3 × ( 4 - 2 ) x² ÷ 6 enter.

### Rational and irrational results

A rational number is a fraction of integers. An irrational number has a decimal that never ends and never repeats. Here are the rules for combining them.

1. Rational $\pm$ rational is rational. Rational $\times$ rational is rational. Rational $\div$ rational (nonzero divisor) is rational.
2. Rational $\pm$ irrational is irrational.
3. Nonzero rational $\times$ or $\div$ irrational is irrational.
4. Irrational with irrational can be either. $\sqrt2\cdot\sqrt2=2$ is rational, but $\sqrt2\cdot\sqrt3=\sqrt6$ is irrational. $\sqrt2+(-\sqrt2)=0$ is rational, but $\sqrt2+\sqrt3$ is irrational.

The exception in rule 3 is $0$: $0\cdot\sqrt2=0$ is rational.

### Classify results

Classify each as rational or irrational.

1. $\frac12+\sqrt5$: rational plus irrational, so irrational.
2. $\sqrt{3}\cdot\sqrt{12}$: this is $\sqrt{36}=6$, so rational.
3. $(2+\sqrt7)-\sqrt7$: this equals $2$, so rational.
4. $4\pi$: nonzero rational times irrational, so irrational.

### Splitting a bill

Three friends buy items costing $\$12$ each and a $\$4$ snack for the group. The total is $3\cdot 12+4=40$, not $(3+12)\cdot 4$. Order of operations makes multiplication come first. If a fence is $\pi$ times a rational diameter of 10 feet, the length $10\pi$ is irrational, so any decimal you write is only an approximation.

### Rules at a glance

| Operation | Result |
|---|---|
| Rational + rational | Rational |
| Rational + irrational | Irrational |
| Nonzero rational × irrational | Irrational |
| Irrational + irrational | Could be either |
| Irrational × irrational | Could be either |
| Addition identity / inverse of $a$ | $0$ / $-a$ |
| Multiplication identity / inverse of $a$ | $1$ / $1/a$ |

### Common mistakes

- Doing multiplication before division always. They are equal in rank, so go left to right: $8\div 2\cdot 4=16$, not $1$.
- Treating subtraction as commutative. $9-4\neq 4-9$.
- Distributing wrongly: $2(3+4)\neq 2\cdot3+4$. Multiply every term inside.
- Assuming irrational times irrational is irrational. $\sqrt2\cdot\sqrt2=2$.
- Forgetting $-3^2=-9$ because the exponent goes before the negative sign, while $(-3)^2=9$.

### Remember

The properties let you rearrange and regroup sums and products safely, but not subtraction or division. Use the order of operations every time, and remember that mixing rational and irrational numbers usually gives irrational, except for cases like $\sqrt2\cdot\sqrt2$.

### Recap

- Addition and multiplication are commutative and associative.
- $a(b+c)=ab+ac$.
- Identities are 0 (addition) and 1 (multiplication); inverses are $-a$ and $1/a$.
- Order: parentheses, exponents, multiply/divide left to right, add/subtract left to right.
- Rational with rational stays rational (nonzero divisor).
- Rational with irrational is irrational (nonzero rational for products).
- Irrational with irrational can be either.

### Check your understanding

1. Which equation is an example of the distributive property?

   **A. $3(4+5)=3\cdot4+3\cdot5$** (correct)
   B. $3+(4+5)=(3+4)+5$
   C. $3\cdot4=4\cdot3$
   D. $3+0=3$

   *Why:* The distributive property multiplies a number by each term in a sum. The second option is the associative property, which only regroups and does not spread multiplication across a sum.

2. What is the value of $20-4\cdot 3+8\div 2$?

   **A. $12$** (correct)
   B. $4$
   C. $28$
   D. $36$

   *Why:* Multiply and divide first: $4\cdot3=12$ and $8\div2=4$. Then $20-12+4=12$. Working strictly left to right gives 28, because it skips doing multiplication and division first.

3. What is $-3^2+(5-1)^2\div 2$?

   **A. $-1$** (correct)
   B. $17$
   C. $1$
   D. $-9$

   *Why:* $-3^2=-9$. Then $(4)^2\div2=16\div2=8$. So $-9+8=-1$. Reading $-3^2$ as $(-3)^2=9$ would give 17.

4. Which expression is a rational number?

   **A. $\sqrt{5}\cdot\sqrt{5}$** (correct)
   B. $\sqrt{5}+1$
   C. $\sqrt{5}\cdot 2$
   D. $\sqrt{5}+\sqrt{3}$

   *Why:* $\sqrt5\cdot\sqrt5=5$, which is rational. $\sqrt5+1$ is rational plus irrational, so it is irrational. It tempts learners who think a rational plus an irrational can be rational.

5. Which statement is always true?

   **A. The sum of a rational and an irrational number is irrational.** (correct)
   B. The product of two irrational numbers is irrational.
   C. The sum of two irrational numbers is irrational.
   D. The product of a rational and an irrational number is irrational.

   *Why:* A rational plus an irrational is always irrational. The last option fails when the rational is 0, since $0\cdot\sqrt2=0$.

---

## 7.3 🔢 Factors, Divisibility, Odd and Even

*You will be able to list factors and multiples, test divisibility by digit rules, and decide if sums and products of integers are odd or even.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 3.1 Prime and Composite Numbers, https://openstax.org/books/contemporary-mathematics/pages/3-1-prime-and-composite-numbers  
Hand corrections: 6 (len() is not allowed; the keyed 6 factors is right; nonsense option replaced; misconceptions matched to their options; wrong key: 7+3+2+6 = 18, so the digit is 2; ...)

**Terms**

- **Factor**: A whole number that divides another number with no remainder.
- **Multiple**: The result of multiplying a number by a whole number such as 1, 2, 3, and so on.
- **Divisible**: A number is divisible by another if dividing leaves no remainder.
- **Digit sum**: The total you get by adding all the digits of a number.
- **Even number**: An integer that is a multiple of 2, such as -4, 0 or 10.
- **Odd number**: An integer that leaves remainder 1 when divided by 2, such as -3, 1 or 7.

### Factors and multiples

A **factor** of a number divides it evenly, with no remainder. A **multiple** of a number is what you get when you multiply it by 1, 2, 3, and so on.

To list all factors of a number:
1. Start with 1 and the number itself.
2. Try 2, 3, 4, and so on in order.
3. When $a \times b$ equals the number, write both $a$ and $b$.
4. Stop when the next number to try is bigger than a number already found as a partner.

To list multiples, count by the number: the multiples of 6 are 6, 12, 18, 24, ... They go on forever. Every number is a factor and a multiple of itself.

### List the factors of 36

1. $1 \times 36 = 36$, so 1 and 36.
2. $2 \times 18 = 36$, so 2 and 18.
3. $3 \times 12 = 36$, so 3 and 12.
4. $4 \times 9 = 36$, so 4 and 9.
5. 5 does not divide 36. $6 \times 6 = 36$, so 6.

Factors of 36: 1, 2, 3, 4, 6, 9, 12, 18, 36. The first four multiples of 36 are 36, 72, 108, 144.

### Divisibility rules

A divisibility rule lets you test a number using its digits, with no long division.

- **2**: the last digit is 0, 2, 4, 6 or 8.
- **3**: the digit sum is divisible by 3.
- **4**: the last two digits form a number divisible by 4.
- **5**: the last digit is 0 or 5.
- **6**: divisible by both 2 and 3.
- **8**: the last three digits form a number divisible by 8.
- **9**: the digit sum is divisible by 9.
- **10**: the last digit is 0.

### Test 5,832

1. Last digit is 2, so it is divisible by 2.
2. Digit sum: $5+8+3+2=18$. 18 is divisible by 3 and by 9, so 5,832 is divisible by 3 and 9.
3. Divisible by 2 and 3, so by 6.
4. Last two digits 32: $32 \div 4 = 8$, so divisible by 4.
5. Last three digits 832: $832 \div 8 = 104$, so divisible by 8.
6. Last digit is not 0 or 5, so not divisible by 5 or 10.

Answer: divisible by 2, 3, 4, 6, 8, 9.

### Odd and even reasoning

An **even** integer is a multiple of 2. An **odd** integer is one more than an even integer. This holds for negatives and 0 too (0 is even).

Sums:
- even + even = even
- odd + odd = even
- even + odd = odd

Products:
- If any factor is even, the product is even.
- The product is odd only when every factor is odd.

Subtracting follows the same pattern as adding. To reason about any integer, you can write an even number as $2k$ and an odd number as $2k+1$.

### Is $3n + 4$ odd or even?

Here $n$ is any integer.
1. If $n$ is even, $3n$ is even (even factor n), and $3n+4$ is even + even = even.
2. If $n$ is odd, $3n$ is odd times odd = odd, and $3n+4$ is odd + even = odd.

Answer: it depends on $n$: it has the same oddness or evenness as $n$. Check: $n=2$ gives 10 (even); $n=3$ gives 13 (odd).

### Sharing snacks

A manager has 84 granola bars and wants to hand out equal shares to 6 teams with none left over. Digit sum $8+4=12$ is divisible by 3, and 84 is even, so 84 is divisible by 6. Each team gets $84 \div 6 = 14$ bars.

### Rules at a glance

| Test | Look at | Rule |
|---|---|---|
| 2 | last digit | even digit |
| 3 | digit sum | divisible by 3 |
| 4 | last 2 digits | divisible by 4 |
| 5 | last digit | 0 or 5 |
| 6 | 2 and 3 | both pass |
| 8 | last 3 digits | divisible by 8 |
| 9 | digit sum | divisible by 9 |
| 10 | last digit | 0 |
| even + odd | | odd |
| odd × even | | even |

### Common mistakes

- **Forgetting 1 and the number itself** as factors. Always start with the pair $1 \times n$.
- **Mixing factors and multiples.** Factors are small or equal to the number; multiples are large or equal.
- **Using digit sum for 4 or 8.** Those rules use the last two or three digits, not the digit sum.
- **Thinking divisible by 3 means divisible by 9.** 12 has digit sum 3, so 3 works but 9 does not.
- **Saying odd + odd is odd.** It is even: $3+5=8$.
- **Treating 0 as neither.** 0 is even.

### Remember

Factors divide a number evenly, and digit rules let you test this quickly. For odd and even, one even factor makes a product even, and two numbers of the same type add to an even number.

### Recap

- Factors divide evenly; multiples are the number times 1, 2, 3, ...
- Find factors in pairs, starting with 1 and the number.
- 3 and 9 use the digit sum; 4 uses the last two digits; 8 the last three.
- 6 needs both 2 and 3.
- Even + even and odd + odd are even; even + odd is odd.
- A product is even if any factor is even.

### Check your understanding

1. How many factors does 20 have?

   **A. 6** (correct)
   B. 4
   C. 5
   D. 10

   *Why:* The factors are 1, 2, 4, 5, 10, 20, which is 6. Answering 4 counts only 2, 4, 5, 10 and leaves out 1 and 20.

2. Which number is divisible by 9?

   **A. 4,725** (correct)
   B. 4,726
   C. 3,820
   D. 5,126

   *Why:* For 4,725 the digit sum is 18, which is divisible by 9. The option 3,820 has digit sum 13, and ending in 0 only helps with 10 and 5.

3. The number 7,3_6 has a missing middle digit. Which digit makes it divisible by 3?

   **A. 2** (correct)
   B. 1
   C. 3
   D. 4

   *Why:* Digit sum is $7+3+6=16$ plus the missing digit. Digit 2 gives 18, which is divisible by 3. Digit 1 gives 17, which is not.

4. If $a$ is odd and $b$ is even, which expression is always odd?

   A. $ab$
   **B. $a+b$** (correct)
   C. $a+1$
   D. $2a+b$

   *Why:* Odd plus even is odd. The product $ab$ is even because $b$ is even, and $2a+b$ is even plus even.

---

## 7.4 🔢 Primes and Prime Factorization

*Tell prime from composite numbers, write any whole number as a product of primes, and use that to find the GCF and LCM in word problems.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 3.1 Prime and Composite Numbers, https://openstax.org/books/contemporary-mathematics/pages/3-1-prime-and-composite-numbers  
Hand corrections: 4 (named the option by a 1-based number; blank note filled; a question about the form of the answer: two options equal 180 on purpose; blank note filled; notes matched to options)

**Terms**

- **prime number**: A whole number greater than 1 whose only factors are 1 and itself.
- **composite number**: A whole number greater than 1 that has more than two factors.
- **prime factorization**: A way of writing a whole number greater than 1 as a product of primes.
- **Fundamental Theorem of Arithmetic**: Every whole number greater than 1 is a product of primes in exactly one way, apart from the order.
- **greatest common factor (GCF)**: The largest number that divides evenly into every number in a group.
- **least common multiple (LCM)**: The smallest positive number that every number in a group divides into evenly.

### Primes and composites

A **factor** of a number divides into it with no remainder. A **prime** has exactly two factors: 1 and itself. A **composite** has more than two factors.

Examples: $7$ is prime (factors 1, 7). $12$ is composite (factors 1, 2, 3, 4, 6, 12). The number $1$ has only one factor, so it is neither prime nor composite. The number $2$ is the only even prime.

To test whether a number is prime:
1. If it is 1, it is not prime.
2. Try dividing by the primes 2, 3, 5, 7, 11, ... in order.
3. Stop when you reach a prime whose square is bigger than the number.
4. If none divided evenly, the number is prime.

### Is 91 prime?

1. $2$: 91 is odd, no.
2. $3$: digits sum $9+1=10$, not a multiple of 3, no.
3. $5$: it does not end in 0 or 5, no.
4. $7$: $7\times 13=91$, yes.

So 91 has a factor other than 1 and itself. **91 is composite.** (Try $97$: not divisible by 2, 3, 5, 7, and $11^2=121>97$, so 97 is prime.)

### Prime factorization

The **Fundamental Theorem of Arithmetic** says every whole number greater than 1 is a product of primes in only one way (the order does not matter). Writing it is called the **prime factorization**.

Method (factor tree):
1. Split the number into any two factors.
2. Keep splitting each composite factor.
3. Stop when every branch is prime.
4. Write the primes as a product, using exponents for repeats, such as $2^3$.

Divisibility tips: by 2 if the last digit is even; by 3 if the digit sum is a multiple of 3; by 5 if it ends in 0 or 5.

### Factor 360

1. $360 = 36\times 10$.
2. $36 = 6\times 6 = 2\cdot3\cdot2\cdot3$.
3. $10 = 2\cdot 5$.
4. Collect: three 2s, two 3s, one 5.

$$360 = 2^3\cdot 3^2\cdot 5$$

Check: $8\cdot 9\cdot 5=360$. Starting with a different split, such as $360 = 8\times 45$, gives the same primes.

### GCF and LCM from prime factorizations

Write each number as a product of primes with exponents.

**GCF:** take only the primes that appear in all the numbers, each with its **smallest** exponent, and multiply.

**LCM:** take every prime that appears in any number, each with its **largest** exponent, and multiply.

Use the GCF for splitting things into equal groups. Use the LCM for "when will these happen together again?" problems.

### GCF and LCM of 360 and 84

1. $360=2^3\cdot3^2\cdot5$ and $84=2^2\cdot3\cdot7$.
2. GCF: shared primes are 2 and 3. Smallest exponents: $2^2$ and $3^1$. GCF $=4\cdot3=12$.
3. LCM: all primes 2, 3, 5, 7 with largest exponents: $2^3\cdot3^2\cdot5\cdot7=8\cdot9\cdot35=2520$.

**GCF = 12, LCM = 2520.**

### Schedules and grouping

One bus comes every 12 minutes and another every 18 minutes. They leave together at 8:00. When do they next leave together?

$12=2^2\cdot3$ and $18=2\cdot3^2$. LCM $=2^2\cdot3^2=36$. They leave together again after 36 minutes, at 8:36.

Grouping: 24 apples and 36 oranges are packed into identical bags with nothing left over. The most bags is the GCF: $24=2^3\cdot3$, $36=2^2\cdot3^2$, GCF $=2^2\cdot3=12$ bags.

### GCF versus LCM

| | GCF | LCM |
|---|---|---|
| Primes used | Only those shared by all | All primes that appear |
| Exponent used | Smallest | Largest |
| Size | At most the smallest number | At least the largest number |
| Typical question | Equal groups, biggest piece | When again together |

### Common mistakes

- Calling 1 prime. It has only one factor, so it is not prime.
- Calling 2 not prime, or thinking all odd numbers are prime. 2 is prime, and 9, 15, 21 are odd and composite.
- Stopping a factor tree at a composite such as 4 or 9. Keep going until every factor is prime.
- Mixing up the exponent rule: smallest for GCF, largest for LCM.
- Multiplying the numbers to get the LCM. That gives a common multiple, but often not the least one.

### Remember

Every whole number greater than 1 has exactly one prime factorization. Compare factorizations: smallest shared exponents give the GCF, largest exponents of all primes give the LCM.

### Recap

- A prime has exactly two factors; a composite has more; 1 is neither.
- Test primes by dividing by primes until the prime squared exceeds the number.
- Use a factor tree to write a number as a product of primes with exponents.
- GCF: shared primes, smallest exponents.
- LCM: all primes, largest exponents.
- GCF fits equal grouping problems; LCM fits repeating schedule problems.

### Check your understanding

1. Which of these numbers is prime?

   A. $51$
   B. $57$
   **C. $53$** (correct)
   D. $49$

   *Why:* 53 is not divisible by 2, 3, 5 or 7, and $11^2>53$, so it is prime. 51 is tempting but $3\times17=51$.

2. What is the prime factorization of $180$?

   **A. $2^2\cdot3^2\cdot5$** (correct)
   B. $2\cdot3^2\cdot10$
   C. $2^3\cdot3\cdot5$
   D. $2^2\cdot 3\cdot 5^2$

   *Why:* $180=4\cdot45=2^2\cdot3^2\cdot5$. The option with a factor of 10 is not a prime factorization, because 10 is not prime.

3. For $60=2^2\cdot3\cdot5$ and $90=2\cdot3^2\cdot5$, what is the GCF?

   A. $180$
   B. $15$
   C. $60$
   **D. $30$** (correct)

   *Why:* Smallest exponents: $2^1\cdot3^1\cdot5=30$. 180 is the LCM, which is the tempting wrong choice.

4. One light blinks every 8 seconds and another every 12 seconds. They blink together now. After how many seconds do they next blink together?

   A. $4$
   B. $96$
   C. $20$
   **D. $24$** (correct)

   *Why:* $8=2^3$ and $12=2^2\cdot3$, so LCM $=2^3\cdot3=24$. 96 is a common multiple but not the least.

---

## 7.5 📏 Absolute Value and Distance

*You will be able to find the absolute value of a number or expression and use it as a distance between two numbers or readings, such as temperatures or elevations.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 3.2 The Integers, https://openstax.org/books/contemporary-mathematics/pages/3-2-the-integers  
Hand corrections: 7 (a bare | splits the table cell; a bare | splits the table cell; a bare | splits the table cell; a bare | splits the table cell; -|x| is 0 when x = 0; ...)

**Terms**

- **absolute value**: The absolute value of a number is its distance from zero on the number line, written $|x|$, and it is never negative.
- **piecewise definition**: A rule that uses one formula for some inputs and a different formula for others, like $|x|=x$ when $x\ge 0$ and $|x|=-x$ when $x<0$.
- **distance between two points**: The distance between $a$ and $b$ on the number line is $|a-b|$, which equals $|b-a|$.
- **difference of readings**: The size of the gap between two measurements, found as $|a-b|$ and given with units.

### What absolute value means

The **absolute value** of a number is how far it is from $0$ on the number line. Distance is never negative, so absolute value is never negative. We write it as $|x|$.

For example, $5$ is 5 steps from zero, and $-5$ is also 5 steps from zero. So $|5|=5$ and $|-5|=5$.

The **piecewise definition** gives two rules:

$$|x|=\begin{cases}x & \text{if } x\ge 0\\ -x & \text{if } x<0\end{cases}$$

Steps to find $|x|$:
1. Look at the number inside the bars.
2. If it is zero or positive, keep it.
3. If it is negative, change its sign (the opposite of a negative is positive).

If there is an expression inside, first work it out, then apply the rules. So $|3-8|=|-5|=5$. A minus sign in front of the bars stays outside: $-|4|=-4$.

### Evaluating absolute values

Find $|-7|+|3|-|{-2}|$ and $|2-9|$.

Step 1: $|-7|=7$ because $-7$ is negative, so we use $-(-7)=7$.
Step 2: $|3|=3$.
Step 3: $|-2|=2$.
Step 4: $7+3-2=8$.

For $|2-9|$: first $2-9=-7$, then $|-7|=7$.

Answers: $8$ and $7$.

On the TI-30XS, press the math key, choose abs(, then type the number, e.g. abs(2-9) gives 7.

### Distance between two numbers

The **distance** between two points $a$ and $b$ on the number line is the size of the gap between them. The formula is:

$$d(a,b)=|a-b|=|b-a|$$

Steps:
1. Subtract one number from the other (either order).
2. Take the absolute value of the result.

The order does not matter because $a-b$ and $b-a$ are opposites, and opposites have the same absolute value.

Absolute value also writes ranges briefly. $|x-3|<2$ means $x$ is less than 2 units from 3, so $1<x<5$.

### Distance between points

Find the distance between $-4$ and $9$.

Step 1: Subtract: $9-(-4)=9+4=13$.
Step 2: Absolute value: $|13|=13$.

Check the other order: $|-4-9|=|-13|=13$. Same.

Answer: $13$ units.

Second example: which numbers are within 2 of $3$? Write $|x-3|\le 2$, giving $1\le x\le 5$.

### Absolute value in real situations

Many real questions ask "how far apart?" or "what is the difference?" without caring about direction. Use $|a-b|$ for these.

Steps:
1. Write down the two readings, with their signs.
2. Subtract one from the other.
3. Take the absolute value.
4. Write the answer with units (degrees, feet, dollars).

### Temperature difference

At night the temperature is $-12^\circ$F. At noon it is $9^\circ$F. How many degrees apart are they?

Step 1: $9-(-12)=21$.
Step 2: $|21|=21$.

Answer: $21$ degrees F.

On the TI-30XS: abs(9 - (-12)) gives 21. Use the (-) key for the negative sign.

### Elevation of a hike

A hiker starts at a lake $150$ feet below sea level (elevation $-150$ ft) and climbs to a camp at $420$ feet above sea level. The climb is $|420-(-150)|=|570|=570$ feet. If she then goes to a cave at $-30$ ft, the distance from camp to cave is $|-30-420|=450$ feet. Absolute value gives a length, never a negative one.

### Key rules side by side

| Idea | Rule | Example |
|---|---|---|
| Absolute value, $x\ge0$ | $\lvert x\rvert=x$ | $\lvert 6\rvert=6$ |
| Absolute value, $x<0$ | $\lvert x\rvert=-x$ | $\lvert -6\rvert=6$ |
| Distance | $\lvert a-b\rvert=\lvert b-a\rvert$ | $\lvert 2-10\rvert=8$ |
| Minus outside | $-\lvert x\rvert$ is never positive | $-\lvert -3\rvert=-3$ |
| Real situation | $\lvert a-b\rvert$ with units | $\lvert -5-8\rvert=13$ degrees |

### Common mistakes

- **Thinking $|-5|=-5$.** Absolute value is never negative. Negative inside means flip the sign.
- **Making every number negative-proof by dropping the sign inside sums.** $|3-8|$ is $5$, not $11$. Work out the inside first.
- **Using $|a|+|b|$ for distance.** Distance between $-4$ and $9$ is $|9-(-4)|=13$, and subtracting a negative means adding.
- **Ignoring a minus outside the bars.** $-|-3|=-3$, not $3$.
- **Forgetting units.** Say 21 degrees, not just 21.

### Remember

Absolute value is distance from zero, so it is never negative: keep non-negative numbers, flip negative ones. The distance between any two numbers is $|a-b|$, and in real situations give it with units.

### Recap

- $|x|=x$ if $x\ge0$ and $|x|=-x$ if $x<0$.
- Work out the expression inside the bars first.
- $|x|$ is the distance from $0$ and is never negative.
- Distance between $a$ and $b$ is $|a-b|=|b-a|$.
- $|x-c|<r$ means $x$ is within $r$ of $c$.
- For temperatures and elevations, subtract, take absolute value, and add units.

### Check your understanding

1. What is the value of $|4-11|$?

   **A. $7$** (correct)
   B. $-7$
   C. $15$
   D. $-15$

   *Why:* $4-11=-7$, and the absolute value of $-7$ is $7$. The option $-7$ forgets that absolute value is never negative.

2. What is the value of $-|-9|+|2|$?

   **A. $-7$** (correct)
   B. $11$
   C. $7$
   D. $-11$

   *Why:* $|-9|=9$, so $-|-9|=-9$. Then $-9+2=-7$. Choosing $11$ ignores the minus sign outside the bars.

3. What is the distance between $-6$ and $5$ on the number line?

   **A. $11$** (correct)
   B. $1$
   C. $-11$
   D. $30$

   *Why:* $|5-(-6)|=|11|=11$. Choosing $1$ comes from subtracting $6$ from $5$ as if $-6$ were $6$.

4. A submarine is at $-85$ meters and a boat is at $+3$ meters relative to sea level. How far apart are they vertically?

   **A. $88$ meters** (correct)
   B. $82$ meters
   C. $-88$ meters
   D. $255$ meters

   *Why:* $|3-(-85)|=88$ meters. Choosing $82$ subtracts $3$ from $85$, which ignores that one is below and the other above sea level.

5. On Monday the low was $-4^\circ$F and on Tuesday the low was $-15^\circ$F. By how many degrees did the low differ?

   **A. $11$** (correct)
   B. $19$
   C. $-11$
   D. $60$

   *Why:* $|-4-(-15)|=|11|=11$ degrees. Choosing $19$ adds the sizes, which is only right when the numbers are on opposite sides of zero.

---

## 7.6 🔬 Scientific Notation: Write, Compute, Compare

*Convert numbers to and from scientific notation, multiply, divide and compare them, and use this with very large or very small real-world quantities.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 3.9 Scientific Notation, https://openstax.org/books/contemporary-mathematics/pages/3-9-scientific-notation  
Hand corrections: 6 (whole numbers exclude negatives; whole numbers exclude negatives; TI-30XS MultiView has its own x10^n key; TI-30XS MultiView has its own x10^n key; ...)

**Terms**

- **Scientific notation**: A way to write a number as $a \times 10^n$ with $1 \le |a| < 10$ and $n$ an integer.
- **Coefficient**: The number $a$ in front of the power of 10; it must be at least 1 and less than 10.
- **Exponent**: The power $n$ of 10, which tells how many places the decimal point moves.
- **Adjusting the form**: Moving the decimal point in the coefficient and changing the exponent to match, so the coefficient is back between 1 and 10.
- **$\times10^n$ key**: The TI-30XS key that enters "times 10 to a power" in one step.
- **Order of magnitude**: The size of a number as shown by its power of 10, used to compare numbers quickly.

### What scientific notation is

Scientific notation is a short way to write very big or very small numbers. It looks like $a \times 10^n$. The coefficient $a$ must be at least 1 and less than 10. The exponent $n$ is an integer (positive, negative or zero).

**Standard form to scientific notation:**
1. Put the decimal point after the first non-zero digit. This gives $a$.
2. Count how many places you moved the point. This is $|n|$.
3. If the original number was 10 or more, $n$ is positive. If it was between 0 and 1, $n$ is negative.

**Scientific notation to standard form:** if $n$ is positive, move the point right $n$ places. If $n$ is negative, move it left $|n|$ places. Fill empty places with zeros.

### Converting both ways

Write $45{,}600{,}000$ in scientific notation.
1. Put the point after the 4: $4.56$.
2. The point moved 7 places left, so $n=7$.
3. Answer: $4.56\times10^7$.

Write $0.00032$ in scientific notation.
1. Put the point after the 3: $3.2$.
2. The point moved 4 places right, so $n=-4$.
3. Answer: $3.2\times10^{-4}$.

Write $7.1\times10^{-3}$ in standard form.
1. Exponent is $-3$, so move the point 3 places left.
2. Answer: $0.0071$.

### Multiplying and dividing

Powers of 10 follow exponent rules: $10^m \times 10^n = 10^{m+n}$ and $10^m \div 10^n = 10^{m-n}$.

**Multiply:**
1. Multiply the coefficients.
2. Add the exponents.
3. Fix the form if the coefficient is 10 or more or less than 1.

**Divide:**
1. Divide the coefficients.
2. Subtract the exponents (top minus bottom).
3. Fix the form.

**Fixing the form:** each time you move the point one place left in the coefficient, add 1 to the exponent. Each time you move it right, subtract 1.

### Multiply and divide

Compute $(6\times10^5)(4\times10^3)$.
1. $6\times4=24$.
2. $5+3=8$, so we have $24\times10^8$.
3. Fix: $24=2.4\times10^1$, so the result is $2.4\times10^9$.

Compute $\dfrac{3\times10^{-2}}{6\times10^{4}}$.
1. $3\div6=0.5$.
2. $-2-4=-6$, so we have $0.5\times10^{-6}$.
3. Fix: $0.5=5\times10^{-1}$, so the result is $5\times10^{-7}$.

### Using the TI-30XS

To enter $a\times10^n$, type $a$, press the $\times10^n$ key, then type $n$. For negative $n$, use the (-) key, not the minus key.

Example: for $(6\times10^5)(4\times10^3)$, press 6, $\times10^n$, 5, ×, 4, $\times10^n$, 3, Enter. The screen may show $2.4E9$ or $2400000000$. The display $2.4E9$ means $2.4\times10^9$. Read the number after E as the exponent. If the setting is Sci, answers always show with E.

### Comparing numbers

To compare positive numbers in scientific notation:
1. Make sure both are in proper form.
2. The larger exponent is the larger number.
3. If exponents are equal, the larger coefficient is the larger number.

For small numbers, remember $10^{-3}$ is bigger than $10^{-5}$, because $-3>-5$. To order a list, sort by exponent first, then by coefficient within each exponent. For negative numbers, the order flips.

### Ordering quantities

Order from smallest to largest: $3.2\times10^{-4}$, $8.1\times10^{-5}$, $2.5\times10^{-4}$.
1. Exponents: $-5$ is the smallest, so $8.1\times10^{-5}$ is first.
2. The other two both have $-4$. Compare coefficients: $2.5<3.2$.
3. Order: $8.1\times10^{-5},\ 2.5\times10^{-4},\ 3.2\times10^{-4}$.

### Distance and time

Light travels about $3\times10^5$ km each second. The Sun is about $1.5\times10^8$ km from Earth. Time $=$ distance $\div$ speed.

$\dfrac{1.5\times10^8}{3\times10^5}=0.5\times10^3=5\times10^2$ seconds.

That is 500 seconds, about 8 minutes, for sunlight to reach Earth.

### Rules at a glance

| Task | Coefficients | Exponents | Then |
|---|---|---|---|
| Multiply | Multiply | Add | Fix form |
| Divide | Divide | Subtract | Fix form |
| Compare | Check second | Check first | Larger exponent wins |
| Big number | $a$ from 1 to 10 | Positive $n$ | Point moves right |
| Small number | $a$ from 1 to 10 | Negative $n$ | Point moves left |

### Common mistakes

- **Leaving $24\times10^8$ as is.** The coefficient must be below 10. Move the point and change the exponent.
- **Adding exponents when dividing.** Subtract them.
- **Wrong sign on small numbers.** $0.003$ is $3\times10^{-3}$, not $3\times10^{3}$.
- **Comparing coefficients first.** $9\times10^2$ is smaller than $1\times10^3$. Check exponents first.
- **Thinking $10^{-5}>10^{-3}$.** The more negative exponent is smaller.
- **Using the minus key on the calculator** for a negative exponent. Use (-).

### Remember

Scientific notation is $a\times10^n$ with $1\le a<10$. Multiply or divide the coefficients, add or subtract the exponents, then fix the form. To compare, look at exponents first and coefficients second.

### Recap

- Write numbers as $a\times10^n$ with $1\le|a|<10$.
- Big numbers have positive $n$; small numbers between 0 and 1 have negative $n$.
- Multiply: multiply coefficients, add exponents.
- Divide: divide coefficients, subtract exponents.
- Always fix the coefficient afterward.
- On the TI-30XS use the $\times10^n$ key; read $E$ as "times 10 to the".
- Compare exponents first, then coefficients.

### Check your understanding

1. Which is $0.000075$ written in scientific notation?

   **A. $7.5\times10^{-5}$** (correct)
   B. $7.5\times10^{5}$
   C. $7.5\times10^{-4}$
   D. $75\times10^{-6}$

   *Why:* Move the point 5 places right to get 7.5, so the exponent is $-5$. Using $-4$ miscounts the places. $75\times10^{-6}$ has a coefficient that is too big.

2. What is $(5\times10^4)(8\times10^6)$ in scientific notation?

   **A. $4\times10^{11}$** (correct)
   B. $40\times10^{10}$
   C. $4\times10^{10}$
   D. $13\times10^{10}$

   *Why:* $5\times8=40$ and $4+6=10$, giving $40\times10^{10}$. Fix the form: $40=4\times10^1$, so the result is $4\times10^{11}$. The $40\times10^{10}$ option is not in proper form.

3. What is $\dfrac{9\times10^{3}}{3\times10^{-2}}$?

   A. $3\times10^{1}$
   **B. $3\times10^{5}$** (correct)
   C. $3\times10^{-5}$
   D. $27\times10^{1}$

   *Why:* $9\div3=3$ and $3-(-2)=5$, so the result is $3\times10^5$. Getting $10^1$ means you added the exponents.

4. Which number is the largest?

   A. $9.9\times10^{-3}$
   **B. $1.1\times10^{-2}$** (correct)
   C. $8.0\times10^{-3}$
   D. $9.0\times10^{-4}$

   *Why:* The exponent $-2$ is the largest, so $1.1\times10^{-2}$ is the largest. $9.9\times10^{-3}$ has a bigger coefficient but a smaller exponent.

---

## 7.7 📏 Unit Conversion and Sensible Precision

*Convert units within and between systems, including rates, area and volume, and round answers to a sensible precision.*  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 9.1 The Metric System, https://openstax.org/books/contemporary-mathematics/pages/9-1-the-metric-system; OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 9.2 Measuring Area, https://openstax.org/books/contemporary-mathematics/pages/9-2-measuring-area  
Hand corrections: 6 (26.2 x 1.609 = 42.1558; title did not match the content; blank note filled; notes matched to options; 3.4 m has 2 significant digits, so 11 ft (the lesson's own rule); ...)

**Terms**

- **conversion factor**: A fraction equal to 1 that relates two units, such as $\frac{12\text{ in}}{1\text{ ft}}$.
- **unit cancelling**: Multiplying so that the same unit appears on top and bottom and removes itself.
- **metric system**: Measurement units based on tens, such as meters, grams and liters.
- **US customary system**: The units used in the US, such as feet, pounds and gallons.
- **rate**: A comparison of two different units, such as miles per hour.
- **square unit**: A unit that measures area, such as square feet ($\text{ft}^2$).
- **cubic unit**: A unit that measures volume, such as cubic feet ($\text{ft}^3$).
- **precision**: How finely a measurement is given, shown by its last digit or decimal place.
- **significant digits**: The meaningful digits of a measurement, which limit how many digits an answer should show.

### Conversion factors

A **conversion factor** is a fraction equal to 1. Since 1 ft = 12 in, both $\frac{12\text{ in}}{1\text{ ft}}$ and $\frac{1\text{ ft}}{12\text{ in}}$ equal 1. Multiplying by 1 does not change the amount, only the unit.

1. Write the starting amount.
2. Multiply by a factor with the unit you want to remove on the bottom.
3. Check that the old unit cancels and the new unit is left.
4. Multiply the numbers on top, divide by the numbers on the bottom.

### Feet to inches

Convert 7 ft to inches.

$7\text{ ft}\times\frac{12\text{ in}}{1\text{ ft}}=84\text{ in}$

Feet cancel. Answer: 84 in. To go from 90 minutes to hours, use $90\text{ min}\times\frac{1\text{ h}}{60\text{ min}}=1.5\text{ h}$.

### Between systems

To switch between metric and US customary units, use a conversion factor that you are given or know. Common ones: 1 mi ≈ 1.609 km, 1 in = 2.54 cm, 1 lb ≈ 0.4536 kg, 1 gal ≈ 3.785 L. The method is the same: put the unit you want to cancel on the bottom. These factors are approximate, so your answer is approximate too.

### Miles to kilometers

Convert 26.2 mi to kilometers using 1 mi = 1.609 km.

$26.2\text{ mi}\times\frac{1.609\text{ km}}{1\text{ mi}}=42.16\text{ km}$

On the TI-30XS press 26.2 × 1.609 ENTER. Answer: about 42.2 km.

### Converting rates

A **rate** has two units, like miles per hour. Convert the top unit and the bottom unit separately by chaining factors in one line. Each factor cancels one old unit.

### 60 mph to feet per second

Use 1 mi = 5280 ft, 1 h = 60 min, 1 min = 60 s.

$\frac{60\text{ mi}}{1\text{ h}}\times\frac{5280\text{ ft}}{1\text{ mi}}\times\frac{1\text{ h}}{60\text{ min}}\times\frac{1\text{ min}}{60\text{ s}}=\frac{60\cdot5280}{3600}=88\text{ ft/s}$

Answer: 88 ft/s.

### Squared and cubed units

For area, the unit is squared, so the conversion factor must be squared too. Since 1 yd = 3 ft, we get $1\text{ yd}^2=3^2=9\text{ ft}^2$. For volume, cube it: $1\text{ yd}^3=3^3=27\text{ ft}^3$. Square or cube both the number and the unit. Do not just reuse 3.

### Square yards to square feet

A room is 20 $\text{yd}^2$. Find its area in $\text{ft}^2$.

$20\text{ yd}^2\times\frac{9\text{ ft}^2}{1\text{ yd}^2}=180\text{ ft}^2$

Answer: 180 $\text{ft}^2$. Also, 1 m = 100 cm gives $1\text{ m}^2=10{,}000\text{ cm}^2$.

### Sensible precision

A result cannot be more exact than the measurements behind it. If a length is 4.2 m (two digits), do not report 12.6384 m. Round to about the same number of significant digits as the least precise measurement.

1. Keep all digits in the calculator during the work.
2. Round only at the end.
3. Match the answer to the least precise given number.

Exact counts and exact definitions (12 in = 1 ft) do not limit precision.

### Rounding at the end

A board is 2.5 m long. Convert to feet using 1 m = 3.281 ft.

$2.5\times3.281=8.2025$

2.5 has two significant digits, so round to 8.2 ft. Answer: about 8.2 ft.

### Speed limit abroad

A European road sign says 120 km/h. To compare with US limits: $120\text{ km/h}\times\frac{1\text{ mi}}{1.609\text{ km}}\approx74.6$. With a 2-digit-style sign, report about 75 mph.

### Conversion rules

| Situation | Factor used | Example |
|---|---|---|
| Length | 1 yd = 3 ft | 5 yd = 15 ft |
| Area | $1\text{ yd}^2=9\text{ ft}^2$ | 2 yd² = 18 ft² |
| Volume | $1\text{ yd}^3=27\text{ ft}^3$ | 2 yd³ = 54 ft³ |
| Rate | Chain one factor per unit | mi/h to ft/s |

### Common mistakes

- Putting the factor upside down. Check that the old unit cancels.
- Using 3 instead of 9 for yd² to ft². Square the factor.
- Rounding in the middle of the work. This builds up error; round at the end.
- Reporting every calculator digit. Match the precision of the data.
- Converting only one unit in a rate.

### Remember

Multiply by fractions equal to 1 so the unwanted unit cancels, and square or cube the factor for area or volume. Round only at the end, to match the data.

### Recap

- A conversion factor is a fraction equal to 1.
- Cancel the old unit, keep the new one.
- Use known factors to cross between metric and US units.
- For rates, chain factors for each unit.
- Square the factor for area, cube it for volume.
- Round only at the end, to a sensible precision.

### Check your understanding

1. How many inches are in 5.5 ft?

   **A. $66$ in** (correct)
   B. $0.46$ in
   C. $60.5$ in
   D. $17$ in

   *Why:* $5.5\times12=66$. Dividing by 12 gives 0.46, which uses the factor upside down.

2. Using 1 in = 2.54 cm, how many centimeters are in 10 in?

   A. $3.94$ cm
   **B. $25.4$ cm** (correct)
   C. $12.54$ cm
   D. $2.54$ cm

   *Why:* $10\times2.54=25.4$ cm. Dividing gives 3.94, which uses the factor upside down.

3. A car goes 30 m/s. How many meters per minute is that?

   A. $0.5$ m/min
   B. $90$ m/min
   **C. $1800$ m/min** (correct)
   D. $1.8$ m/min

   *Why:* One minute is 60 s, so $30\times60=1800$ m/min. Dividing by 60 gives 0.5, which is wrong because more seconds pass in a minute.

4. A patio is 50 $\text{ft}^2$. What is its area in $\text{yd}^2$? (1 yd = 3 ft)

   A. $16.7$ $\text{yd}^2$
   B. $150$ $\text{yd}^2$
   C. $450$ $\text{yd}^2$
   **D. $5.6$ $\text{yd}^2$** (correct)

   *Why:* $1\text{ yd}^2=9\text{ ft}^2$, so $50/9\approx5.6$. Dividing by 3 gives 16.7, which forgets to square the factor.

5. A wall is 3.4 m long. Using 1 m = 3.281 ft, which answer has sensible precision?

   A. $11.1554$ ft
   B. $11.16$ ft
   **C. $11$ ft** (correct)
   D. $11.2$ ft

   *Why:* $3.4\times3.281=11.1554$. 3.4 m has two significant digits, so the answer should have two: 11 ft. Reporting 11.2 ft or 11.1554 ft claims more accuracy than the measurement has.
