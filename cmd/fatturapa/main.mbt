///|
let usage =
  #|Check Italian FatturaPA e-invoices.
  #|
  #|Usage: fatturapa [--italian] [--json] [--list] FILE...
  #|
  #|  --italian  explain the problems in Italian
  #|  --json     print the problems as JSON
  #|  --list     print number, date, parties and total instead of checking
  #|
  #|Exit code: 0 if no invoice has errors, 1 if one does, 2 if a file could
  #|not be read or the command is wrong.

///|
/// Today in Italy, where SdI is, written `2026-12-31`. The clock is moved to
/// summer time all year round, so an invoice is never called future-dated
/// while it is already that day in Italy.
fn today_in_italy() -> String {
  let hours = @env.now() / 3_600_000UL + 2UL
  date_of_day((hours / 24UL).to_int())
}

///|
/// The date that comes `days` days after 1970-01-01.
fn date_of_day(days : Int32) -> String {
  let mut year = 1970
  let mut left = days
  for ;; {
    let length = if is_leap(year) { 366 } else { 365 }
    if left < length {
      break
    }
    left -= length
    year += 1
  }
  let february = if is_leap(year) { 29 } else { 28 }
  let mut month = 1
  for length in [31, february, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31] {
    if left < length {
      break
    }
    left -= length
    month += 1
  }
  let two = (n : Int32) => n.to_string().pad_start(2, '0')
  "\{year}-\{two(month)}-\{two(left + 1)}"
}

///|
fn is_leap(year : Int32) -> Bool {
  year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
}

///|
test "dates" {
  assert_eq(date_of_day(0), "1970-01-01")
  assert_eq(date_of_day(19782), "2024-02-29")
  assert_eq(date_of_day(20088), "2024-12-31")
  assert_eq(date_of_day(20816), "2026-12-29")
}

///|
async fn print_error(text : String) -> Unit {
  @stdio.stderr.write(@utf8.encode(text + "\n"))
}

///|
async fn main {
  let files = []
  let mut language = @invoice.English
  let mut json = false
  let mut list = false
  for argument in @env.args()[1:] {
    match argument {
      "--italian" => language = Italian
      "--json" => json = true
      "--list" => list = true
      "--help" | "-h" => {
        println(usage)
        return
      }
      [.. "--", ..] => {
        print_error("unknown option \{argument}\n\n\{usage}")
        @env.exit(2)
      }
      file => files.push(file)
    }
  }
  if files.is_empty() {
    print_error(usage)
    @env.exit(2)
  }
  let mut exit_code = 0
  let results : Map[String, Json] = Map([])
  for file in files {
    let bytes = @fs.read_binary(file) catch {
      reason => {
        print_error("\{file}: \{reason}")
        exit_code = 2
        continue
      }
    }
    if list {
      if !print_invoices(file, bytes) {
        exit_code = 2
      }
      continue
    }
    let issues = @invoice.check_bytes(bytes, today=today_in_italy())
    if json {
      results[file] = Json::array(issues.map(ToJson::to_json))
    } else {
      for issue in issues {
        println("\{file}:\{issue.to_text(language~)}")
      }
      if issues.is_empty() {
        println(
          "\{file}: \{if language == Italian { "nessun problema trovato" } else { "no problems found" }}",
        )
      }
    }
    if @invoice.is_rejected(issues) && exit_code == 0 {
      exit_code = 1
    }
  }
  if json {
    println(Json::object(results).stringify(indent=2))
  }
  if exit_code != 0 {
    @env.exit(exit_code)
  }
}

///|
/// Print one line per invoice, with tabs, ready for a spreadsheet.
async fn print_invoices(file : String, bytes : Bytes) -> Bool {
  let invoices = match @invoice.decode(bytes) {
    Some(xml) =>
      @invoice.read(xml) catch {
        ReadError(reason) => {
          print_error("\{file}: \{reason}")
          return false
        }
      }
    None => {
      print_error("\{file}: unknown or wrong text encoding")
      return false
    }
  }
  for i in invoices {
    println(
      "\{i.date}\t\{i.number}\t\{i.kind}\t\{i.seller.name}\t\{i.buyer.name}\t\{i.total}\t\{i.currency}",
    )
  }
  true
}
