using MathML, BenchmarkTools

const SUITE = BenchmarkGroup()

str_apply = """
<apply>
  <plus/>
  <ci>x</ci>
  <apply><times/><cn>2</cn><ci>y</ci></apply>
</apply>
"""

str_nested = """
<apply>
  <plus/>
  <apply><exp/><ci>x</ci></apply>
  <apply><divide/><cn>1</cn><apply><plus/><ci>y</ci><cn>3</cn></apply></apply>
  <apply><power/><ci>z</ci><cn>2</cn></apply>
</apply>
"""

str_eq = """
<math xmlns="http://www.w3.org/1998/Math/MathML">
  <apply>
    <eq/>
    <apply><plus/><ci>x</ci><cn>1</cn></apply>
    <cn>2</cn>
  </apply>
</math>
"""

# =============================================================================
# Parsing
# =============================================================================

str_wide_plus_512 = "<apply><plus/>" * join("<ci>x_$i</ci>" for i in 1:512) * "</apply>"
str_wide_plus_1024 = "<apply><plus/>" * join("<ci>x_$i</ci>" for i in 1:1024) * "</apply>"
str_wide_and_512 = "<apply><and/>" * join("<ci>x_$i</ci>" for i in 1:512) * "</apply>"
str_wide_and_1024 = "<apply><and/>" * join("<ci>x_$i</ci>" for i in 1:1024) * "</apply>"

SUITE["parse"] = BenchmarkGroup()

SUITE["parse"]["apply"] = @benchmarkable MathML.parse_str($str_apply)
SUITE["parse"]["nested"] = @benchmarkable MathML.parse_str($str_nested)
SUITE["parse"]["equation"] = @benchmarkable MathML.parse_str($str_eq)
SUITE["parse"]["wide_plus_512"] = @benchmarkable MathML.parse_str($str_wide_plus_512)
SUITE["parse"]["wide_plus_1024"] = @benchmarkable MathML.parse_str($str_wide_plus_1024)
SUITE["parse"]["wide_and_512"] = @benchmarkable MathML.parse_str($str_wide_and_512)
SUITE["parse"]["wide_and_1024"] = @benchmarkable MathML.parse_str($str_wide_and_1024)
