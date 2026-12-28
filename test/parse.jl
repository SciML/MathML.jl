using MathML, EzXML, Symbolics, SpecialFunctions, Test
using Symbolics: variable
# these tests mimic the README examples
fn = "data/math.xml"
doc = readxml(fn)
num = MathML.parse_node(doc.root)
@variables compartment k1 S1
true_num = prod([compartment, k1, S1])
@test isequal(num, [true_num])

fn = "data/eq.xml"
doc = readxml(fn)
eqs = MathML.parse_node(doc.root)
@variables T I Par_94 Par_90
true_eqs = [
    T ~ Par_94,
    I ~ Par_90,
]
@test isequal(eqs, true_eqs)

@variables w x y z a b t

str = "<apply><compose/><ci>x</ci><ci>y</ci><ci>z</ci></apply>"
@test isequal(MathML.parse_str(str), x ∘ y ∘ z)

str = """<cn type="rational">22<sep/>7</cn>"""
@test isequal(MathML.parse_str(str), 22 // 7)

str = """<cn type="rational">2147483648<sep/>3</cn>"""
@test isequal(MathML.parse_str(str), Int64(2147483648) // 3)

str = """<cn type="rational">1<sep/>2147483648</cn>"""
@test isequal(MathML.parse_str(str), 1 // Int64(2147483648))

str = """<cn type="e-notation">5<sep/>2</cn>"""
@test isequal(MathML.parse_str(str), 500)

str = """<cn type="e-notation"> 1.7 <sep/> -3 </cn>"""
@test MathML.parse_str(str) ≈ 0.0017

str = """<cn type="complex-polar"> 2 <sep/> 3.1415 </cn>"""
@test isapprox(MathML.parse_str(str), Complex(-2, 0), atol = 1.0e-3)

str = """<cn type="complex-cartesian"> 12.3 <sep/> 5 </cn>"""
@test isequal(MathML.parse_str(str), Complex(12.3, 5))

# heaviside and nesting test
str = """
<piecewise>
<piece>
  <apply>
      <divide/>
      <apply>
        <times/>
        <ci>x</ci>
        <apply>
            <plus/>
            <ci>y</ci>
            <apply>
              <times/>
              <ci>z</ci>
              <ci>a</ci>
            </apply>
        </apply>
      </apply>
      <apply>
        <minus/>
        <cn>1</cn>
        <apply>
            <times/>
            <ci>z</ci>
            <ci>b</ci>
        </apply>
      </apply>
  </apply>
  <apply>
      <leq/>
      <ci>t</ci>
      <cn>1</cn>
  </apply>
</piece>
<otherwise>
  <apply>
      <times/>
      <ci>x</ci>
      <ci>y</ci>
  </apply>
</otherwise>
</piecewise>
"""
@test isequal(
    MathML.parse_str(str),
    ifelse(
        ifelse(1.0 - t >= 0, 1, 0) > 0.5,
        x * (y + a * z) * ((1.0 - (b * z))^-1),
        x * y
    )
)

# multi-piece piecewise (with and without <otherwise>)
str = """
<piecewise>
  <piece><cn>1</cn><apply><lt/><ci>x</ci><cn>0</cn></apply></piece>
  <piece><cn>2</cn><apply><gt/><ci>x</ci><cn>1</cn></apply></piece>
  <otherwise><cn>3</cn></otherwise>
</piecewise>
"""
@test isequal(
    MathML.parse_str(str),
    ifelse(
        MathML.H(0.0 - x - MathML.ϵ) > 0.5,
        1.0,
        ifelse(MathML.H(x - 1.0 - MathML.ϵ) > 0.5, 2.0, 3.0)
    )
)

str = """
<piecewise>
  <piece><cn>1</cn><apply><lt/><ci>x</ci><cn>0</cn></apply></piece>
  <piece><cn>2</cn><apply><gt/><ci>x</ci><cn>1</cn></apply></piece>
</piecewise>
"""
@test isequal(
    MathML.parse_str(str),
    ifelse(
        MathML.H(0.0 - x - MathML.ϵ) > 0.5,
        1.0,
        ifelse(MathML.H(x - 1.0 - MathML.ϵ) > 0.5, 2.0, 0.0)
    )
)

# zero-piece piecewise
@test isequal(MathML.parse_str("<piecewise><otherwise><cn>7</cn></otherwise></piecewise>"), 7.0)
@test isequal(MathML.parse_str("<piecewise/>"), 0.0)

# n-ary numeric times preserves pairwise prod (no premature intermediate overflow)
factors = vcat(
    fill(4.0, 384), fill(1.0, 640), fill(4.0, 256), fill(0.25, 640), fill(1.0, 128)
)
times_xml = "<apply><times/>" * join("<cn>$v</cn>" for v in factors) * "</apply>"
@test MathML.parse_str(times_xml) == 1.0

# fixed-arity fast paths reject surplus operands identically to applymap
@test MathML.parse_str("<apply><sin/><cn>0</cn></apply>") == 0.0
@test_throws MethodError MathML.parse_str("<apply><sin/><cn>0</cn><cn>1</cn></apply>")
@test isequal(MathML.parse_str("<apply><eq/><ci>x</ci><ci>y</ci></apply>"), x ~ y)
@test_throws MethodError MathML.parse_str("<apply><eq/><ci>x</ci><ci>y</ci><ci>z</ci></apply>")
@test_throws MethodError MathML.parse_str("<apply><minus/><cn>1</cn><cn>2</cn><cn>3</cn></apply>")

# wide symbolic plus and and use batched variadic construction
wide_vars = [(@variables $(Symbol("w_", i)))[1] for i in 1:512]
wide_cis = join("<ci>w_$i</ci>" for i in 1:512)
@test isequal(MathML.parse_str("<apply><plus/>$wide_cis</apply>"), +(wide_vars...))
@test isequal(MathML.parse_str("<apply><and/>$wide_cis</apply>"), *(wide_vars...))

# factorial
str = "<apply><factorial/><ci>x</ci></apply>"
@test isequal(MathML.parse_str(str), SpecialFunctions.gamma(1 + x))

str = "<apply><factorial/><cn>5</cn></apply>"
@test MathML.parse_str(str) == 120

# root: the <degree> is the index of the root, not an exponent
str = """
<apply><root/>
  <degree><ci type="integer">y</ci></degree>
  <ci>x</ci>
</apply>
"""
@test isequal(MathML.parse_str(str), MathML._nth_root(y, x))

root_str(degree, radicand) = "<apply><root/><degree><cn>$degree</cn></degree><cn>$radicand</cn></apply>"
root_str_sym(degree) = "<apply><root/><degree><cn>$degree</cn></degree><ci>x</ci></apply>"
parse_str_root(degree, radicand) = MathML.parse_str(root_str(degree, radicand))
@test MathML.parse_str(root_str(3, 8)) ≈ 2.0
@test MathML.parse_str(root_str(3, -1)) == -1
@test MathML.parse_str(root_str(5, -1)) == -1
@test MathML.parse_str(root_str(5, -32)) ≈ -2.0
@test MathML.parse_str(root_str(3, -8)) ≈ -2.0
@test_throws DomainError MathML.parse_str(root_str(2, -4))
@test_throws DomainError MathML.parse_str(root_str(0, 1))
@test_throws DomainError MathML.parse_str(root_str(0, 2))

str = "<apply><root/><degree><cn>3</cn></degree><ci>x</ci></apply>"
root3 = MathML.parse_str(str)
@test Symbolics.value(substitute(root3, Dict(x => 8.0); fold = Val(true))) ≈ 2.0
@test Symbolics.value(substitute(root3, Dict(x => -8.0); fold = Val(true))) ≈ -2.0
droot3 = expand_derivatives(Differential(x)(root3))
@test Symbolics.value(substitute(droot3, Dict(x => 8.0); fold = Val(true))) ≈ 1 / 12
root3_fn = build_function(root3, x, expression = Val{false})
@test root3_fn(-8.0) ≈ -2.0
@test root3_fn(big"8.0") == big"2.0"
setprecision(BigFloat, 256) do
    @test root3_fn(big"8.0") == big"2.0"
end

str = "<apply><root/><degree><ci>y</ci></degree><ci>x</ci></apply>"
rooty_fn = build_function(MathML.parse_str(str), y, x, expression = Val{false})
@test rooty_fn(3, -8.0) ≈ -2.0
@test_throws DomainError rooty_fn(0, 2.0)
@test rooty_fn(3.0, -8.0) ≈ -2.0
@test_throws DomainError rooty_fn(0, 2.0)
@test_throws DomainError MathML._nth_root(0, 2.0 + 0.0im)
@test_throws DomainError parse_str_root(1.0e20, -8)
@test MathML._nth_root(5, typemin(Int64)) ≈ -(abs(float(typemin(Int64)))^0.2)
@test MathML._nth_root(BigFloat(3), 2.0) isa BigFloat
@test MathML._nth_root(BigFloat(5), 2.0) isa BigFloat

# a minimal dual number: the degree's tangent must survive `_nth_root`
struct MiniDual <: Real
    val::Float64
    der::Float64
end
Base.iszero(d::MiniDual) = iszero(d.val)
Base.inv(d::MiniDual) = MiniDual(inv(d.val), -d.der / d.val^2)
function Base.:^(x::Float64, d::MiniDual)
    v = x^d.val
    return MiniDual(v, v * log(x) * d.der)
end
for (n, r) in ((3, 8.0), (5, 32.0))
    expected = -(r^(1 / n) * log(r)) / n^2
    d = MathML._nth_root(MiniDual(n, 1.0), r)
    @test d isa MiniDual
    @test d.val ≈ 2.0
    @test d.der ≈ expected
    d = rooty_fn(MiniDual(n, 1.0), r)
    @test d isa MiniDual
    @test d.der ≈ expected
end

# derivatives with respect to the degree and the radicand
rooty = MathML.parse_str(str)
drooty = expand_derivatives(Differential(y)(rooty))
@test Symbolics.value(substitute(drooty, Dict(y => 3.0, x => 8.0); fold = Val(true))) ≈
    -(8.0^(1 / 3) * log(8.0)) / 9
drooty_fn = build_function(drooty, y, x, expression = Val{false})
@test drooty_fn(3.0, 8.0) ≈ -(8.0^(1 / 3) * log(8.0)) / 9
@test_throws DomainError substitute(drooty, Dict(y => 3.0, x => -8.0); fold = Val(true))
rootxx = MathML.parse_str(
    "<apply><root/><degree><ci>x</ci></degree><ci>x</ci></apply>"
)
drootxx = expand_derivatives(Differential(x)(rootxx))
@test isempty(Symbolics.get_differential_vars(drootxx))

for (n, at, expected) in (
        (1, 0.0, 1.0), (3, 0.0, Inf), (2, 0.0, Inf), (5, 0.0, Inf),
        (3, -8.0, 1 / 12), (5, -32.0, 1 / 80), (3, 8.0, 1 / 12),
    )
    rn = MathML.parse_str(root_str_sym(n))
    drn = expand_derivatives(Differential(x)(rn))
    @test Symbolics.value(substitute(drn, Dict(x => at); fold = Val(true))) ≈ expected
    drn_fn = build_function(drn, x, expression = Val{false})
    @test drn_fn(at) ≈ expected
end

str = "<apply><root/><ci>x</ci></apply>"
@test isequal(MathML.parse_str(str), sqrt(x))

#
str = """
<apply><divide/>
<ci>x</ci>
<ci>y</ci>
</apply>
"""
@test isequal(MathML.parse_str(str), x / y)

#
str = "<apply><max/><cn>2</cn><cn>3</cn><cn>5</cn></apply>"
@test isequal(MathML.parse_str(str), 5)

#
str = "<apply><min/><ci>x</ci><ci>y</ci></apply>"
@test isequal(MathML.parse_str(str), min(x, y))

#
str = "<apply><minus/><cn>3</cn></apply>"
@test isequal(MathML.parse_str(str), -3)

#
str = "<apply><minus/><ci>x</ci><ci>y</ci></apply>"
@test isequal(MathML.parse_str(str), x - y)

#
str = "<apply><plus/><ci>x</ci><ci>y</ci><ci>z</ci></apply>"
@test isequal(MathML.parse_str(str), x + y + z)

#
str = "<apply><rem/><ci>x</ci><ci>y</ci></apply>"
@test isequal(MathML.parse_str(str), rem(x, y))

#
# str = "<apply><gcd/><ci>a</ci><ci>b</ci><ci>c</ci></apply>" # gcd is a ways off, gröbner bases
# MathML.parse_str(str)
# @test isequal(MathML.parse_str(str), )

#
str = "<apply><abs/><ci>x</ci></apply>"
@test isequal(MathML.parse_str(str), abs(x))

#
# str = """
# <apply><conjugate/>
#   <apply><plus/>
#     <ci>x</ci>
#     <apply><times/><cn>&#x2148;<!--DOUBLE-STRUCK ITALIC SMALL I--></cn><ci>y</ci></apply>
#   </apply>
# </apply>
# """
# MathML.parse_str(str)
# @test isequal(MathML.parse_str(str), )

#  lcm
# str = "<apply><lcm/><ci>a</ci><ci>b</ci><ci>c</ci></apply>"
# MathML.parse_str(str)
# @test isequal(MathML.parse_str(str), )

# floor and ceil - RoundingMode
# str = "<apply><floor/><ci>a</ci></apply>"
# MathML.parse_str(str)
# @test isequal(MathML.parse_str(str), )

#  do we actually want it to evaluate, or maybe just return expr
str = "<apply><gt/><cn>3</cn><cn>2</cn></apply>"
@test isequal(MathML.parse_str(str), true)

#
str = "<apply><lt/><cn>2</cn><cn>3</cn><cn>4</cn></apply>"
@test isequal(MathML.parse_str(str), true)

#
str = "<apply><exp/><ci>x</ci></apply>"
@test isequal(MathML.parse_str(str), exp(x))

#
str = "<apply><ln/><ci>x</ci></apply>"
@test isequal(MathML.parse_str(str), log(x))

#  dopee
str = """
<vector>
  <apply><plus/><ci>x</ci><ci>y</ci></apply>
  <cn>3</cn>
  <cn>7</cn>
</vector>
"""
@test isequal(MathML.parse_str(str), [x + y, 3, 7])

str = "<bvar><ci>x</ci></bvar>"
@test isequal(MathML.parse_str(str), (Num(variable(:x)), 1))

str = "<bvar><ci>x</ci><degree><cn>2</cn></degree></bvar>"
@test isequal(MathML.parse_str(str), (Num(variable(:x)), 2))

str = """
<apply><diff/>
  <bvar><ci>x</ci></bvar>
  <apply><sin/><ci>x</ci></apply>
</apply>
"""
@test isequal(expand_derivatives(MathML.parse_str(str)), cos(Num(variable(:x))))

str = """
<apply><diff/>
  <bvar><ci>x</ci><degree><cn>2</cn></degree></bvar>
  <apply><power/><ci>x</ci><cn>4</cn></apply>
</apply>
"""
@test isequal(expand_derivatives(MathML.parse_str(str)), 12 * Num(variable(:x))^2)

# macro test
ml = MathML"""
<apply><diff/>
  <bvar><ci>x</ci><degree><cn>2</cn></degree></bvar>
  <apply><power/><ci>x</ci><cn>4</cn></apply>
</apply>
"""
@test isequal(expand_derivatives(ml), 12 * Num(variable(:x))^2)

str = """
  <lambda>
    <bvar>
      <ci> x </ci>
    </bvar>
    <bvar>
      <ci> y </ci>
    </bvar>
    <apply>
      <power/>
      <ci> x </ci>
      <ci> y </ci>
    </apply>
  </lambda>
"""
f = parse_str(str)
xml = parsexml(str).root
g = parse_lambda(xml)
@test g(3, 5) == f(3, 5) == [243]
# Symbolics v6+ uses NaNMath.pow internally for power operations, so just check it returns a symbolic expression
@test f(x, y)[1] isa Num

# parse_apply with <ci> as firstelement problem
@test_throws KeyError parse_file("data/err.xml")

# mathml_to_nums dispatches AbstractString -> Document -> Node, all yielding the
# same Vector{Num} of the <ci> symbols (math.xml has compartment, k1, S1).
@variables compartment k1 S1
fn = "data/math.xml"
doc = readxml(fn)
nums_from_node = mathml_to_nums(doc.root)
@test eltype(nums_from_node) == Num
@test Set(nums_from_node) == Set([compartment, k1, S1])
@test isequal(mathml_to_nums(doc), nums_from_node)
@test isequal(mathml_to_nums(fn), nums_from_node)
