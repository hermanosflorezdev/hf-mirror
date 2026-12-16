import java.io.*;
public class Reloj { public static void main(String[] a) throws Exception {
  BufferedReader r = new BufferedReader(new InputStreamReader(System.in)); 
  while (r.readLine() != null) { System.out.println(System.nanoTime()); System.out.flush(); } } }
