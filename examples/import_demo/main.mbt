///|
fn main {
  let csv =
    #|kind,id,concentration,response
    #|standard,L,0,0.1
    #|standard,M,1,0.2
    #|standard,H,2,0.3
    #|sample,T,,0.1
    #|sample,T,,0.3
    #|sample,T,,0.301
  match @qc.audit_csv(csv, 5.0, 2, curve_id="UV-A") {
    Err(e) => println("input error: \{e}")
    Ok(audit) => {
      let q = audit.report.quality[0]
      let last = audit.trace.decisions[2]
      println("\{last.curve_id} \{q.sample_id} valid=\{q.n_valid}/\{q.n_total}")
      if q.mean is Some(mean) {
        println("mean=\{mean}")
      }
      println("row=\{last.row} \{last.position} \{last.reason}")
    }
  }
}
