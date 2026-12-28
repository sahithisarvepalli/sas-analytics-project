# Data Sources

Every dataset is public, and no record describes a real person. The files stay in SAS OnDemand; this repo
holds only totals of groups.

| Client | Kaggle dataset | License on Kaggle | What it is |
| --- | --- | --- | --- |
| Acme Health Plans | [mirichoi0218/insurance](https://www.kaggle.com/datasets/mirichoi0218/insurance) | DbCL 1.0 (open) | Textbook sample of insurance charges, without IDs or names |
| MedTrust Group | [prasad22/healthcare-dataset](https://www.kaggle.com/datasets/prasad22/healthcare-dataset) | CC0 1.0 (public domain) | Synthetic hospital admissions |
| Medicare Synthetic 2009 | [rohitrox/healthcare-provider-fraud-detection-analysis](https://www.kaggle.com/datasets/rohitrox/healthcare-provider-fraud-detection-analysis) | CC0 1.0 (public domain) | Synthetic Medicare claims |

The client names are made up.

## Medicare Synthetic 2009

The members are those of the
[CMS 2008-2010 DE-SynPUF](https://cms.gov/data-research/statistics-trends-and-reports/medicare-claims-synthetic-public-use-files/cms-2008-2010-data-entrepreneurs-synthetic-public-use-file-de-synpuf),
synthetic files that CMS, the US Medicare agency, describes as "in the public domain". CMS also says they
have very limited value for conclusions about real Medicare members. The site says so above the reports.

| Left out | Why |
| --- | --- |
| `Train-1542865627584.csv`, which labels providers as possible fraud | It is not in the CMS files and its origin is unknown |
| Race, county, date of death, physician IDs | No report needs them |
| Procedure codes | The file dropped leading zeros, so code 66 could be 66 or 00.66 |
| The `Test_` files | The `Train_` files alone are a complete set of claims |

Ages are worked out on 31 December 2009, the day of the last claim (`data_as_of`).

Eleven chronic conditions and end-stage renal disease are read, for the condition report and the model.

## Before You Add a Dataset

1. Find the original source. The license an uploader chose is not enough.
2. Check that the license allows this use and that no record describes a real person.
3. Map only the columns that a report needs, and mark the rest `_IGNORE_`.
4. Add a row above, and a `data_note` if readers could take the data for real.
