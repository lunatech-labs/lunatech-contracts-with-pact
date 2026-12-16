package storefront

import cats.effect.IO
import org.http4s.circe.CirceEntityDecoder.*
import org.http4s.client.{Client, UnexpectedStatus}
import org.http4s.{Method, Request, Status, Uri}

/** The storefront's HTTP client for the product catalogue. This is the code the pact test exercises. */
final class CatalogueClient(http: Client[IO], catalogueUri: Uri):

  def findProduct(id: String): IO[Option[CatalogueProduct]] =
    val request = Request[IO](Method.GET, catalogueUri / "products" / id)
    http.run(request).use { response =>
      response.status match
        case Status.Ok       => response.as[CatalogueProduct].map(Some(_))
        case Status.NotFound => IO.pure(None)
        case other           => IO.raiseError(UnexpectedStatus(other, request.method, request.uri))
    }
