///|
/// One observation from a batch. Standards must have a known concentration.
#derive(Debug, ToJson)
pub(all) struct Observation {
  kind : String
  id : String
  concentration : Double?
  response : Double
  row : Int32
}

///|
#derive(Debug, ToJson)
pub(all) struct Fit {
  slope : Double
  intercept : Double
  r2 : Double
  min_x : Double
  max_x : Double
  n : Int32
}

///|
#derive(Debug, ToJson)
pub(all) struct Residual {
  row : Int32
  id : String
  concentration : Double
  observed : Double
  predicted : Double
  residual : Double
}

///|
#derive(Debug, ToJson)
pub(all) struct Estimate {
  row : Int32
  sample_id : String
  response : Double
  concentration : Double?
  valid : Bool
  flag : String
}

///|
#derive(Debug, ToJson)
pub(all) struct SampleQC {
  sample_id : String
  n_total : Int32
  n_valid : Int32
  mean : Double?
  sd : Double?
  rsd_percent : Double?
  flags : Array[String]
}

///|
#derive(Debug, ToJson)
pub(all) struct Report {
  fit : Fit
  standards : Array[Residual]
  samples : Array[Estimate]
  quality : Array[SampleQC]
  rsd_limit_percent : Double
  min_replicates : Int32
}
