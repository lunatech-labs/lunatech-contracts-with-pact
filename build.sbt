ThisBuild / scalaVersion := "3.3.9"
ThisBuild / organization := "demo.pact"
ThisBuild / scalacOptions ++= Seq("-deprecation", "-feature", "-unchecked")

val http4sVersion          = "0.23.39"
val circeVersion           = "0.14.17"
val logbackVersion         = "1.5.38"
val munitCatsEffectVersion = "2.2.1"
val pact4sVersion          = "0.18.1"

lazy val commonSettings = Seq(
  libraryDependencies ++= Seq(
    "org.http4s"     %% "http4s-ember-server" % http4sVersion,
    "org.http4s"     %% "http4s-ember-client" % http4sVersion,
    "org.http4s"     %% "http4s-dsl"          % http4sVersion,
    "org.http4s"     %% "http4s-circe"        % http4sVersion,
    "io.circe"       %% "circe-generic"       % circeVersion,
    "ch.qos.logback"  % "logback-classic"     % logbackVersion,
    "org.typelevel"  %% "munit-cats-effect"   % munitCatsEffectVersion % Test,
    "io.github.jbwheatley" %% "pact4s-munit-cats-effect" % pact4sVersion % Test
  ),
  // `make` builds into target/demo (-Ddemo.target), apart from an IDE compiling this project
  // into target/: otherwise each can delete the other's classes mid-demo.
  target := sys.props.get("demo.target").fold(target.value)(dir => baseDirectory.value / dir),
  Test / fork := true,
  Test / envVars += "pact_do_not_track" -> "true"
)

// CONSUMER: the web shop. Calls product-catalogue over HTTP.
lazy val storefront = (project in file("storefront"))
  .settings(commonSettings)
  .settings(
    name := "storefront",
    // The consumer pact test writes the contract here.
    Test / javaOptions += s"-Dpact.rootDir=${(baseDirectory.value / "target" / "pacts").getAbsolutePath}"
  )

// PROVIDER: owns the product data.
lazy val productCatalogue = (project in file("product-catalogue"))
  .settings(commonSettings)
  .settings(name := "product-catalogue")

lazy val root = (project in file("."))
  .aggregate(storefront, productCatalogue)
  .settings(name := "contracts-with-pact", publish / skip := true)
