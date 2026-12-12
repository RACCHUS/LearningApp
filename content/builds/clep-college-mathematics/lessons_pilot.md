# CLEP College Mathematics: lesson pilot (stage 3)

Status: **superseded by `lessons.md`** (all 49 lessons, with the pilot's 4.6 slip corrected and 3.6 regenerated). Batch `ffa51893`, pack `clep_lesson` v1 (Sonnet 5.5, low effort), 3 lessons, real cost $0.065 (worst case was $0.28).

| Lesson | Result |
|---|---|
| 3.6 Standard Deviation: Measuring Spread | failed: questions[1]: option lengths differ too much (47/15) |
| 4.6 Compound and Continuous Interest | accepted |
| 6.2 If-Then Statements and Their Relatives | accepted |

What the checks do not cover, and I read by hand: every worked example and every numeric answer were re-computed (all correct); the explanations match the concept descriptions; calculator steps name TI-30XS keys. One small wording slip: lesson 4.6 says "press 2nd then the $e^x$ key (above the ln key)"; on the TI-30XS you press 2nd and then the ln key itself, since $e^x$ is printed above it. I'll fix this by hand when the course is assembled. Lesson 3.6 failed only because one wrong option is three times longer than another, and is regenerated in the next batch.

Review questions:
1. Is the reading level and length right for the learners (adults returning to math, often on a phone)?
2. Is the amount of calculator guidance right?
3. Anything to change before the other 46 lessons are written the same way?

---

## 📊 Standard Deviation: Measuring Spread

*You will be able to explain what standard deviation measures and tell which data set or graph has the larger spread without calculating.*  
Objective: 3.6 Explain what standard deviation measures and compare spread between data sets  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 8.4 Range and Standard Deviation, https://openstax.org/books/contemporary-mathematics/pages/8-4-range-and-standard-deviation

**Terms**

- **mean**: The average of a data set: the sum of the values divided by how many values there are.
- **standard deviation**: A number that tells how far the values in a data set typically are from the mean.
- **spread**: How scattered or tightly packed the values of a data set are.
- **range**: The largest value minus the smallest value in a data set.
- **histogram**: A bar graph where each bar shows how many data values fall in an interval.

### What standard deviation means

The **mean** is the average of the data. Most values are not exactly equal to the mean. Some are above it and some are below it.

**Standard deviation** tells you how far values typically are from the mean. Think of it as the "typical distance from the average." You do not need to calculate it on this exam. You only need to know what it means.

Rules to remember:
1. A larger standard deviation means the values are more spread out.
2. A smaller standard deviation means the values are packed close to the mean.
3. A standard deviation of $0$ means all values are equal. Nothing is away from the mean.
4. Standard deviation is never negative.

### Which list has standard deviation 0?

List A: 5, 5, 5, 5. List B: 4, 5, 5, 6.

Step 1: Find each mean. Both means are $5$.
Step 2: Ask how far each value is from $5$. In A, every value is $5$, so the distance is always $0$.
Step 3: In B, some values are $1$ away from the mean.

Answer: List A has standard deviation $0$. List B has a small positive standard deviation.

### Comparing spread

**Spread** is how scattered the data are. To compare two data sets, look at how far the values are from the center. You do not need a calculator.

Steps:
1. Check whether the means are about the same.
2. Look at how far the values stretch from the center. The **range** (largest minus smallest) is a quick clue.
3. In a **histogram** (a bar graph of counts), tall bars bunched near the middle mean a small standard deviation. Bars reaching far out to both sides, or tall bars at the ends, mean a large one.
4. The set that is more spread out has the larger standard deviation.

### Two lists, same mean

Set X: 48, 49, 50, 51, 52. Set Y: 30, 40, 50, 60, 70.

Step 1: Both means are $50$.
Step 2: Set X ranges from 48 to 52, so its range is $4$.
Step 3: Set Y ranges from 30 to 70, so its range is $40$.
Step 4: Y's values are much farther from $50$ than X's values.

Answer: Set Y has the larger standard deviation.

### Two bus routes

Two bus routes both take 30 minutes on average. Route A takes between 28 and 32 minutes every day. Route B takes anywhere from 15 to 45 minutes. Both have the same mean, but Route B has the larger standard deviation. If you must arrive on time, Route A is the safer choice because it is more predictable.

### Small vs. large standard deviation

| Feature | Small standard deviation | Large standard deviation |
|---|---|---|
| Values | Close to the mean | Far from the mean |
| Histogram | Narrow, tall bars in the middle | Wide, bars far out |
| Range | Usually small | Usually large |
| Predictability | High | Low |
| Extreme case | $0$ when all values equal | Grows as values scatter |

### Common mistakes

- **Thinking a bigger mean means bigger standard deviation.** The mean is the center, not the spread. Two sets can have very different means and the same spread.
- **Judging by the tallest bar.** A tall bar only shows a common value. Look at how far the bars stretch out.
- **Thinking standard deviation can be negative.** It is $0$ or more.
- **Thinking the number of values sets the spread.** More values do not mean more spread. Look at distance from the mean.
- **Thinking $0$ means the mean is $0$.** It means all values are the same.

### Remember this

Standard deviation measures the typical distance of values from the mean. Bigger means more spread out, and $0$ means all values are the same.

### Recap

- Standard deviation is the typical distance from the mean.
- It is $0$ only when all values are equal, and is never negative.
- More spread out means a larger standard deviation.
- Compare sets by looking at how far values stretch from the center, using the range or histogram shape.
- Sets with the same mean can have different standard deviations.

### Check your understanding

1. What does the standard deviation of a data set measure?

   **A. How far values typically are from the mean** (correct)
   B. How large the mean of the values is
   C. The difference between the largest and smallest values
   D. How many values are in the data set

   *Why:* Standard deviation describes the typical distance of values from the mean. The range is only largest minus smallest, so it is a different measure, though it can hint at spread.

2. A data set has a standard deviation of $0$. What must be true?

   A. The mean is $0$
   **B. All values are equal** (correct)
   C. Half the values are negative
   D. There is only one tall bar and others are short

   *Why:* A standard deviation of 0 means no value is away from the mean, so all values are equal. The mean can be any number, so 0 does not mean the mean is 0.

3. Set P: 20, 22, 25, 28, 30. Set Q: 5, 15, 25, 35, 45. Both have mean $25$. Which statement is true?

   A. P has the larger standard deviation
   **B. Q has the larger standard deviation** (correct)
   C. They have the same standard deviation
   D. Q has a standard deviation of $0$

   *Why:* Q's values are farther from 25 (range 40) than P's values (range 10), so Q is more spread out. Having the same mean does not mean the same spread.

4. Two histograms have the same mean. Histogram 1 has tall bars close to the center. Histogram 2 has bars spread evenly across a wide interval. Which has the larger standard deviation?

   A. Histogram 1, because its bars are taller
   B. Both are equal, because the means match
   **C. Histogram 2, because its values are more spread out** (correct)
   D. Histogram 1, because it has a higher peak

   *Why:* Histogram 2's values reach farther from the mean, so its standard deviation is larger. Tall bars near the center mean values are clustered, which gives a smaller standard deviation.

---

## 💰 Compound and Continuous Interest

*You will be able to find the final amount for yearly, monthly, daily and continuous compounding, use logarithms for doubling time and decay, and compare how compounding frequency changes the result.*  
Objective: 4.6 Calculate compound and continuous interest  
Further reading: OpenStax Contemporary Mathematics (CC BY-NC-SA 4.0, link only), Section 6.4 Compound Interest, https://openstax.org/books/contemporary-mathematics/pages/6-4-compound-interest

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

Continuous compounding means interest is added at every instant. The formula is $A=Pe^{rt}$, where $e\approx2.71828$ is a special constant. On the TI-30XS, press 2nd then the $e^x$ key (above the ln key), type $rt$, close the bracket, and multiply by $P$.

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

## 🔀 If-Then Statements and Their Relatives

*Name the parts of an if-then statement, write its converse, inverse and contrapositive, decide which are equivalent, and find a counterexample to a false claim.*  
Objective: 6.2 Work with conditional statements and their converse, inverse and contrapositive  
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
