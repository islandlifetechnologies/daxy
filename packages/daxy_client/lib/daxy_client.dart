/// The application-side client for the Daxy runtime proxy.
///
/// An application that wants its HTTP traffic observed or rewritten by Daxy
/// talks to the Daxy server through a [DaxyClient], which routes proxied
/// requests and receives the server's `onExecute` callbacks.
library;

export 'src/daxy_client.dart';
