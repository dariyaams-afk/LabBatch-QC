///|
fn main {
  let argv = @env.args()
  let csv = if argv.length() > 1 {
    argv[1]
  } else {
    "kind,id,concentration,response\nstandard,S0,0,1\nstandard,S1,1,3\nstandard,S2,2,5\nstandard,S3,3,7\nsample,A,,3\nsample,A,,3.2\nsample,B,,9"
  }
  let limit = if argv.length() > 2 {
    @string.parse_double(argv[2][:]) catch {
      _ => {
        println("ERROR: invalid RSD threshold")
        @env.exit(2)
      }
    }
  } else {
    10.0
  }
  let repeats = if argv.length() > 3 {
    @string.parse_int(argv[3][:]) catch {
      _ => {
        println("ERROR: invalid repeat count")
        @env.exit(2)
      }
    }
  } else {
    2
  }
  match @qc.run_csv(csv, limit, repeats) {
    Ok(report) => println(@json.ToJson::to_json(report).stringify())
    Err(error) => {
      println("ERROR: \{error}")
      @env.exit(2)
    }
  }
}
