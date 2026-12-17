/*******************************************************************************
 Project: Sleep Duration and Cholesterol Among U.S. Adults
 Primary statistical programmer: Haley Luu
 Institution: UTHealth Houston School of Public Health
 Original analysis: Spring 2025 | Portfolio edition: December 2026

 Attribution: Collaborative graduate research project with two coauthors
 (names withheld in this portfolio edition). This is not a solo-authored study.
 Data: Instructor-compiled public-use NHANES 2017-March 2020 pre-pandemic data
 Original software: Stata BE 19.0

 Purpose: Examine associations between average sleep duration and total
 cholesterol (mg/dL) and the total cholesterol-to-HDL ratio (TC/HDL).

 Reproduction: Put this do-file and Group4_NHANES_Sleep_lipid.dta in the same
 folder. Set Stata's working directory to that folder before running, or pass
 the folder as an argument: do nhanes_sleep_cholesterol.do "path/to/folder"
 Outputs are written to outputs/ and replaced on subsequent runs.

 Revision notes: Relative input path, clearer comments, corrected sex labels,
 explicit reference categories, validation checks and output exports added.
 The complete-case criteria, sleep calculation, outcomes, covariates and
 ordinary least squares models from the submitted do-file are retained.
 The original analysis did not account for NHANES weights, strata or clusters;
 results describe the analytic sample and are not national estimates.
 Weekday and weekend sleep hours are averaged equally, as in the original.
 The compiled dataset is the starting point; raw NHANES merging is not part
 of this workflow. No additional eligibility exclusions have been introduced.
*******************************************************************************/

version 19.0
clear all
set more off
set level 95

* optional project directory argument
args project_dir
if `"`project_dir'"' != "" {
    cd `"`project_dir'"'
}

* check that the source data are available before starting
local input "Group4_NHANES_Sleep_lipid.dta"
capture confirm file "`input'"
if _rc {
    display as error "Dataset not found. Set the working directory to the folder containing `input'."
    exit 601
}

capture mkdir "outputs"
capture mkdir "outputs/figures"
capture log close _all
log using "outputs/nhanes_analysis.log", text replace

use "`input'", clear

* use only variables required for the original analysis
local core sleephr_wkday sleephr_wkend T_Chol HDLC bcbmi age sex PA_level4 INDFMPIR race hilipid_med CVD_HX
keep `core'

*******************************************************************************
* 1. data cleaning and missing values
*******************************************************************************

* record the initial sample and assess missingness
count
local n_initial = r(N)
misstable summarize `core'

* count complete cases using the preliminary analysis variables
local prelim sleephr_wkday sleephr_wkend T_Chol HDLC bcbmi age sex PA_level4 INDFMPIR race
egen missings_prelim = rowmiss(`prelim')
count if missings_prelim == 0
local n_prelim = r(N)

* apply the complete-case criteria from the final submitted analysis
egen missings_core = rowmiss(`core')
drop if missings_core > 0
count
local n_final = r(N)

display as text "Initial sample: " as result `n_initial'
display as text "Preliminary complete cases: " as result `n_prelim'
display as text "Final complete cases: " as result `n_final'

* validate the expected counts for this particular instructor-provided dataset
assert `n_initial' == 8885
assert `n_prelim' == 6425
assert `n_final' == 6081
assert HDLC > 0 & T_Chol > 0
assert inlist(sex, 1, 2)
assert inlist(race, 1, 2, 3, 4, 5)
assert inlist(PA_level4, 0, 1, 2, 3)
assert inlist(hilipid_med, 0, 1)
assert inlist(CVD_HX, 0, 1)

*******************************************************************************
* 2. generate and label variables
*******************************************************************************

* preserve the original equal-weight mean of weekday and weekend sleep hours
gen avg_sleephr = (sleephr_wkday + sleephr_wkend)/2
label variable avg_sleephr "Average sleep duration (hours)"

* classify sleep duration using 7-8 hours as the reference group
gen avg_sleephr_cat = .
replace avg_sleephr_cat = 1 if avg_sleephr < 7
replace avg_sleephr_cat = 2 if inrange(avg_sleephr, 7, 8)
replace avg_sleephr_cat = 3 if avg_sleephr > 8 & avg_sleephr < .
label define portfolio_sleep 1 "Short (<7 hours)" 2 "Normal (7-8 hours)" 3 "Long (>8 hours)"
label values avg_sleephr_cat portfolio_sleep
label variable avg_sleephr_cat "Average sleep duration category"
assert !missing(avg_sleephr_cat)

* derive the primary outcome
gen tc_hdl_ratio = T_Chol / HDLC if HDLC > 0
label variable tc_hdl_ratio "Total cholesterol-to-HDL ratio"

* the supplied sex variable uses 1=male and 2=female
* the original unused sex_cat recode assumed 0/1; retain the actual sex codes
label define portfolio_sex 1 "Male" 2 "Female"
label values sex portfolio_sex

* use the compiled dataset label rather than describing this as medication alone
label variable hilipid_med "Hyperlipidemia diagnosis or current medication use"

*******************************************************************************
* 3. descriptive statistics and exploration
*******************************************************************************

tabstat T_Chol tc_hdl_ratio, by(avg_sleephr_cat) stats(mean sd n) columns(statistics)
tabstat bcbmi age INDFMPIR, by(avg_sleephr_cat) stats(mean sd n) columns(statistics)
tab avg_sleephr_cat

foreach v in sex PA_level4 race hilipid_med CVD_HX {
    tab avg_sleephr_cat `v', row
}

* save a compact descriptive table; restore the participant-level data afterward
preserve
collapse (count) n=T_Chol (mean) mean_total_chol=T_Chol mean_tc_hdl=tc_hdl_ratio mean_age=age mean_bmi=bcbmi mean_income_ratio=INDFMPIR (sd) sd_total_chol=T_Chol sd_tc_hdl=tc_hdl_ratio sd_age=age sd_bmi=bcbmi sd_income_ratio=INDFMPIR, by(avg_sleephr_cat)
gen sample_percent = 100*n/`n_final'
order avg_sleephr_cat n sample_percent
export delimited using "outputs/descriptive_statistics.csv", replace
restore

*******************************************************************************
* 4. outcome distributions and transformation assessment
*******************************************************************************

* use Stata's original graphical and statistical distribution checks
* Shapiro-Wilk is exploratory; large samples and test-size limits warrant caution
* capture allows the workflow to continue if a test is unavailable for the N

histogram T_Chol, normal title("Histogram of total cholesterol")
graph export "outputs/figures/total_chol_histogram.png", width(1600) replace
graph box T_Chol, title("Boxplot of total cholesterol")
graph export "outputs/figures/total_chol_boxplot.png", width(1600) replace
qnorm T_Chol, title("Q-Q plot of total cholesterol")
graph export "outputs/figures/total_chol_qq.png", width(1600) replace
capture noisily swilk T_Chol

histogram tc_hdl_ratio, normal title("Histogram of TC/HDL ratio")
graph export "outputs/figures/tc_hdl_histogram.png", width(1600) replace
graph box tc_hdl_ratio, title("Boxplot of TC/HDL ratio")
graph export "outputs/figures/tc_hdl_boxplot.png", width(1600) replace
qnorm tc_hdl_ratio, title("Q-Q plot of TC/HDL ratio")
graph export "outputs/figures/tc_hdl_qq.png", width(1600) replace
capture noisily swilk tc_hdl_ratio

* assess distributions by exposure group
histogram T_Chol, by(avg_sleephr_cat, note("")) normal
graph export "outputs/figures/total_chol_histogram_by_sleep.png", width(1800) replace
graph box T_Chol, over(avg_sleephr_cat) title("Total cholesterol by sleep duration")
graph export "outputs/figures/total_chol_boxplot_by_sleep.png", width(1600) replace

histogram tc_hdl_ratio, by(avg_sleephr_cat, note("")) normal xscale(range(0 25)) xlabel(0(5)25)
graph export "outputs/figures/tc_hdl_histogram_by_sleep.png", width(1800) replace
graph box tc_hdl_ratio, over(avg_sleephr_cat, label(angle(0))) ylabel(0(2)15) yscale(range(0 15)) title("TC/HDL ratio by sleep duration")
graph export "outputs/figures/tc_hdl_boxplot_by_sleep.png", width(1600) replace

forvalues g = 1/3 {
    qnorm T_Chol if avg_sleephr_cat == `g', title("Total cholesterol: sleep group `g'")
    graph export "outputs/figures/total_chol_qq_group`g'.png", width(1600) replace
    capture noisily swilk T_Chol if avg_sleephr_cat == `g'
    qnorm tc_hdl_ratio if avg_sleephr_cat == `g', title("TC/HDL ratio: sleep group `g'")
    graph export "outputs/figures/tc_hdl_qq_group`g'.png", width(1600) replace
    capture noisily swilk tc_hdl_ratio if avg_sleephr_cat == `g'
}

* retain the original natural-log transformation of the ratio
gladder tc_hdl_ratio
graph export "outputs/figures/tc_hdl_transformation_comparison.png", width(1800) replace
gen log_tc_hdl_ratio = log(tc_hdl_ratio)
label variable log_tc_hdl_ratio "Natural log of TC/HDL ratio"

* additional portfolio figure, not a change to the regression methodology
histogram log_tc_hdl_ratio, normal title("Histogram of log-transformed TC/HDL ratio")
graph export "outputs/figures/log_tc_hdl_histogram.png", width(1600) replace

*******************************************************************************
* 5. regression analyses
*******************************************************************************

* retain ordinary least squares and original reference categories
* crude models: sleep duration only
* adjusted models: eight covariates in the final submitted do-file
local adjust age bcbmi ib1.sex ib1.race ib0.PA_level4 INDFMPIR ib0.hilipid_med ib0.CVD_HX

* export all estimated coefficients, including confidence intervals and p-values
* r(table) columns marked as base or omitted are not exported
* the full Stata output is also retained in the analysis log

tempname handle tbl
postfile `handle' str24 outcome str12 model str48 term double beta se ci_lower ci_upper p_value long n using "outputs/regression_results.dta", replace

foreach y in T_Chol log_tc_hdl_ratio {
    foreach m in crude adjusted {
        if "`m'" == "crude" {
            regress `y' ib2.avg_sleephr_cat
        }
        else {
            regress `y' ib2.avg_sleephr_cat `adjust'
        }
        matrix `tbl' = r(table)
        local n_model = e(N)
        local terms : colnames `tbl'
        local k = colsof(`tbl')
        forvalues j = 1/`k' {
            local term : word `j' of `terms'
            if `tbl'[2,`j'] > 0 & `tbl'[2,`j'] < . {
                post `handle' ("`y'") ("`m'") ("`term'") (`tbl'[1,`j']) (`tbl'[2,`j']) (`tbl'[5,`j']) (`tbl'[6,`j']) (`tbl'[4,`j']) (`n_model')
            }
        }
    }
}
postclose `handle'

* write the regression estimates in a portable tabular format
preserve
use "outputs/regression_results.dta", clear
export delimited using "outputs/regression_results.csv", replace
restore

* save a reduced analytic dataset locally without the respondent identifier
* do not redistribute instructor-provided data or derivatives without permission
keep `core' avg_sleephr avg_sleephr_cat tc_hdl_ratio log_tc_hdl_ratio
save "outputs/nhanes_analytic_sample.dta", replace

* report the sample flow as a separate machine-readable file
preserve
clear
set obs 3
gen str40 stage = ""
gen long n = .
replace stage = "Instructor-provided sample" in 1
replace n = `n_initial' in 1
replace stage = "Preliminary complete cases" in 2
replace n = `n_prelim' in 2
replace stage = "Final complete cases" in 3
replace n = `n_final' in 3
export delimited using "outputs/sample_flow.csv", replace
restore

display as text "Analysis complete. Review the log, tables and figures in outputs/."
log close
