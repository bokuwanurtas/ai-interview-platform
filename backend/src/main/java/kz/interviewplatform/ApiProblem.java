package kz.interviewplatform;

import org.springframework.http.HttpStatus;
import org.springframework.http.ProblemDetail;
import org.springframework.web.ErrorResponseException;

import java.net.URI;
import java.util.UUID;

public class ApiProblem extends ErrorResponseException {
    public ApiProblem(HttpStatus status, String code, String detail) {
        super(status, body(status, code, detail), null);
    }

    public static ProblemDetail body(HttpStatus status, String code, String detail) {
        var body = ProblemDetail.forStatusAndDetail(status, detail);
        body.setType(URI.create("about:blank"));
        body.setProperty("code", code);
        body.setProperty("traceId", UUID.randomUUID().toString());
        return body;
    }
}
