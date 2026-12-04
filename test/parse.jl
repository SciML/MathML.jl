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

str = """<cn type="e-notation">5<sep/>2</cn>"""
@test isequal(MathML.parse_str(str), 500)

str = """<cn type="complex-polar"> 2 <sep/> 3.1415 </cn>"""
@test isapprox(MathML.parse_str(str), Complex(-2, 0), atol = 1.0e-3)

str = """<cn type="complex-cartesian"> 12.3 <sep/> 5 </cn>"""
@test isequal(MathML.parse_str(str), Complex(12.3, 5))

# heaviside and nesting test
str = """
<piecewise>
  <piece>
    <apply><minus/><ci>x</ci></apply>
    <apply><lt/><ci>x</ci><cn>0</cn></apply>
  </piece>
  <piece>
    <cn>0</cn>
    <apply><eq/><ci>x</ci><cn>0</cn></apply>
  </piece>
  <piece>
    <ci>x</ci>
    <apply><gt/><ci>x</ci><cn>0</cn></apply>
  </piece>
</piecewise>
"""
# MathML.parse_str(str) # no <otherwise>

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
@test isequal(MathML.parse_str(str), x^(1 / y))

str = "<apply><root/><degree><cn>3</cn></degree><ci>x</ci></apply>"
@test Symbolics.value(substitute(MathML.parse_str(str), Dict(x => 8.0); fold = Val(true))) ≈ 2.0

str = "<apply><root/><ci>x</ci></apply>"
@test isequal(MathML.parse_str(str), sqrt(x))

@testset "Explicit roots" begin
    @test MathML.parse_str("<apply><root/><degree><cn>3</cn></degree><cn>-1</cn></apply>") == -1.0
    @test MathML.parse_str("<apply><root/><degree><cn>3</cn></degree><cn>-8</cn></apply>") ≈ -2.0
    @test MathML.parse_str("<apply><root/><degree><cn>5</cn></degree><cn>-32</cn></apply>") ≈ -2.0

    for (degree, radicand) in ((3, -8.0), (5, -32.0))
        root = MathML.parse_str("<apply><root/><degree><cn>$degree</cn></degree><ci>x</ci></apply>")
        @test Symbolics.value(substitute(root, Dict(x => radicand); fold = Val(true))) ≈ -2.0
        @test build_function(root, x; expression = Val(false))(radicand) ≈ -2.0
    end

    @test_throws DomainError MathML.parse_str("<apply><root/><degree><cn>4</cn></degree><cn>-16</cn></apply>")
    fourth = MathML.parse_str("<apply><root/><degree><cn>4</cn></degree><ci>x</ci></apply>")
    @test_throws DomainError substitute(fourth, Dict(x => -16.0); fold = Val(true))
    compiled = build_function(fourth, x; expression = Val(false))
    @test isnan(compiled(-16.0))
    @test compiled(16.0) ≈ 2.0

    @test MathML.parse_str("<apply><root/><degree><cn>0</cn></degree><cn>0.5</cn></apply>") == 0.0
    @test MathML.parse_str("<apply><root/><degree><cn>0</cn></degree><cn>2</cn></apply>") == Inf
end

@testset "Complex literal roots" begin
    str = """<apply><root/><degree><cn>3</cn></degree><cn type="complex-cartesian">-8<sep/>0</cn></apply>"""
    @test MathML.parse_str(str) ≈ 1 + sqrt(3) * im

    str = """
    <apply><root/>
      <apply><root/>
        <degree><cn type="complex-cartesian">1<sep/>0</cn></degree>
        <cn>-8</cn>
      </apply>
    </apply>
    """
    @test MathML.parse_str(str) ≈ sqrt(8.0) * im
end

@testset "Rational root literals at the signed integer limit" begin
    minimum = typemin(Int)
    rational = """<cn type="rational">$minimum<sep/>1</cn>"""
    expected = Float64(-(-BigFloat(minimum))^(1 // 5))
    @test MathML.parse_str("<apply><root/><degree><cn>5</cn></degree>$rational</apply>") ≈ expected
    @test MathML.parse_str("<apply><root/><degree>$rational</degree><cn>2</cn></apply>") ≈
        Float64(big(2)^(1 / BigFloat(minimum)))
end

@testset "Symbolic root consumers" begin
    cube = MathML.parse_str("<apply><root/><degree><cn>3</cn></degree><apply><exp/><ci>x</ci></apply></apply>")
    solutions = Symbolics.symbolic_solve(cube ~ 8, x)
    @test solutions !== nothing &&
        Symbolics.value(substitute(only(solutions), Dict(); fold = Val(true))) ≈ 3 * log(8)
    @test occursin("cbrt(", Symbolics.build_function(cube, x; target = Symbolics.CTarget()))

    fifth = MathML.parse_str("<apply><root/><degree><cn>5</cn></degree><ci>x</ci></apply>")
    @test occursin("copysign(pow(copysign(", Symbolics.build_function(fifth, x; target = Symbolics.CTarget()))

    generic = MathML.parse_str("<apply><root/><degree><ci>y</ci></degree><ci>x</ci></apply>")
    @test occursin("pow(", Symbolics.build_function(generic, x, y; target = Symbolics.CTarget()))
    @test_throws DomainError substitute(generic, Dict(x => -8.0, y => 3.0); fold = Val(true))
end

@testset "Odd roots evaluate by runtime argument type" begin
    for degree in (3, 5)
        root = "<apply><root/><degree><cn>$degree</cn></degree><ci>x</ci></apply>"
        f = parse_lambda(parsexml("<lambda><bvar><ci>x</ci></bvar>$root</lambda>").root)
        folded(v) = Symbolics.value(substitute(parse_str(root), Dict(x => v); fold = Val(true)))
        for evaluate in (v -> only(Base.invokelatest(f, v)), folded)
            @test evaluate(1.0 + 0.0im) ≈ 1 + 0im
            @test evaluate(-1.0 + 0.0im) ≈ cispi(1 / degree)
            @test evaluate(-1.0) === -1.0
        end
    end
end

@testset "Reciprocal odd roots keep the sign of zero" begin
    root(radicand) = parse_str("<apply><root/><degree><cn>-3</cn></degree>$radicand</apply>")
    symbolic = root("<ci>x</ci>")
    compiled = build_function(symbolic, x; expression = Val(false))
    for (zero, pole) in ((-0.0, -Inf), (0.0, Inf))
        @test root("<cn>$zero</cn>") == pole
        @test Symbolics.value(substitute(symbolic, Dict(x => zero); fold = Val(true))) == pole
        @test compiled(zero) == pole
    end
end

@testset "Odd root derivatives" begin
    for (degree, radicand, slope) in ((3, -8.0, 1 / 12), (5, -32.0, 1 / 80))
        root = parse_str("<apply><root/><degree><cn>$degree</cn></degree><ci>x</ci></apply>")
        derivative = Symbolics.derivative(root, x)
        @test Symbolics.value(substitute(derivative, Dict(x => radicand); fold = Val(true))) ≈ slope
    end
end

@testset "Unselected piecewise roots" begin
    fourth(radicand) = "<apply><root/><degree><cn>4</cn></degree>$radicand</apply>"
    nonnegative = "<apply><geq/><ci>x</ci><cn>0</cn></apply>"
    negative = "<apply><lt/><ci>x</ci><cn>0</cn></apply>"
    root = fourth("<ci>x</ci>")
    in_piece = "<piecewise><piece>$root$nonnegative</piece><otherwise><cn>7</cn></otherwise></piecewise>"
    in_otherwise = "<piecewise><piece><cn>7</cn>$negative</piece><otherwise>$root</otherwise></piecewise>"
    nested = "<piecewise><piece>$in_piece$nonnegative</piece><otherwise><cn>7</cn></otherwise></piecewise>"
    for str in (in_piece, in_otherwise, nested)
        expr = parse_str(str)
        @test Symbolics.value(substitute(expr, Dict(x => -16.0); fold = Val(true))) == 7.0
        @test Symbolics.value(substitute(expr, Dict(x => 16.0); fold = Val(true))) == 2.0
    end

    literal = fourth("<cn>-16</cn>")
    expr = parse_str("<piecewise><piece>$literal$nonnegative</piece><otherwise><cn>7</cn></otherwise></piecewise>")
    @test Symbolics.value(substitute(expr, Dict(x => -1.0); fold = Val(true))) == 7.0
    @test_throws DomainError substitute(expr, Dict(x => 1.0); fold = Val(true))
    @test_throws DomainError parse_str(literal)
end

@testset "Piecewise guards in lambdas" begin
    for arg in ("x", "y")
        expr = parse_str(
            """
            <piecewise><piece>
              <lambda><bvar><ci>$arg</ci></bvar>
                <apply><root/><degree><cn>-1</cn></degree><ci>$arg</ci></apply>
              </lambda>
              <apply><lt/><ci>x</ci><cn>0</cn></apply>
            </piece><otherwise><cn>7</cn></otherwise></piecewise>
            """
        )
        f = Symbolics.value(substitute(expr, Dict(x => -1.0); fold = Val(true)))
        @test Base.invokelatest(f, 0.5) == [2.0]
    end

    f = parse_str(
        """
        <lambda><bvar><ci>x</ci></bvar>
          <apply><plus/><cn>1</cn><piecewise><piece>
            <apply><root/><degree><cn>4</cn></degree><cn>-16</cn></apply>
            <apply><geq/><ci>x</ci><cn>0</cn></apply>
          </piece><otherwise><cn>7</cn></otherwise></piecewise></apply>
        </lambda>
        """
    )
    @test Base.invokelatest(f, -1.0) == [8.0]
end

@testset "Piecewise root degree" begin
    str = """
    <apply><root/>
      <degree>
        <piecewise>
          <piece><cn>3</cn><apply><gt/><ci>x</ci><cn>0</cn></apply></piece>
          <otherwise><cn>4</cn></otherwise>
        </piecewise>
      </degree>
      <cn>4096</cn>
    </apply>
    """
    root = MathML.parse_str(str)
    @test Symbolics.value(substitute(root, Dict(x => 1.0); fold = Val(true))) ≈ 16.0
    @test Symbolics.value(substitute(root, Dict(x => -1.0); fold = Val(true))) ≈ 8.0
end

@testset "Piecewise radicand" begin
    str = """
    <apply><root/>
      <degree><cn>3</cn></degree>
      <piecewise>
        <piece><cn>-8</cn><apply><gt/><ci>x</ci><cn>0</cn></apply></piece>
        <otherwise><cn>27</cn></otherwise>
      </piecewise>
    </apply>
    """
    root = MathML.parse_str(str)
    @test Symbolics.value(substitute(root, Dict(x => 1.0); fold = Val(true))) ≈ -2.0
    @test Symbolics.value(substitute(root, Dict(x => -1.0); fold = Val(true))) ≈ 3.0
end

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
