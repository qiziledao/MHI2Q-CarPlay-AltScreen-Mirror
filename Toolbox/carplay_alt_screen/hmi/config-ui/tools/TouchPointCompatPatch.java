import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import org.objectweb.asm.ClassReader;
import org.objectweb.asm.ClassVisitor;
import org.objectweb.asm.ClassWriter;
import org.objectweb.asm.MethodVisitor;
import org.objectweb.asm.Opcodes;

/**
 * Point the donated engine at the framework accessor every V6 HMI JAR has.
 *
 * TouchPointEngine calls CarPlayHook.framework(), a helper that only the
 * direct-display hook carries.  All three hooks expose getFrameworkAccess()
 * with the same field, so rewrite the call site instead of patching the two
 * older hooks.
 */
public final class TouchPointCompatPatch {
    private static final String HOOK = "com/luka/carplay/CarPlayHook";
    private static final String DESC =
        "()Lde/audi/atip/base/IFrameworkAccess;";

    private TouchPointCompatPatch() {}

    public static void main(String[] args) throws Exception {
        if (args.length != 2) {
            throw new IllegalArgumentException("usage: input.class output.class");
        }
        final int[] rewritten = new int[1];
        InputStream in = new FileInputStream(args[0]);
        ClassReader reader;
        try { reader = new ClassReader(in); } finally { in.close(); }
        ClassWriter writer = new ClassWriter(reader, ClassWriter.COMPUTE_MAXS);
        ClassVisitor visitor = new ClassVisitor(Opcodes.ASM9, writer) {
            public MethodVisitor visitMethod(int access, String name,
                                             String descriptor,
                                             String signature,
                                             String[] exceptions) {
                MethodVisitor base = super.visitMethod(
                    access, name, descriptor, signature, exceptions);
                return new MethodVisitor(Opcodes.ASM9, base) {
                    public void visitMethodInsn(int opcode, String owner,
                                                String name, String descriptor,
                                                boolean isInterface) {
                        if (opcode == Opcodes.INVOKESTATIC
                                && HOOK.equals(owner)
                                && "framework".equals(name)
                                && DESC.equals(descriptor)) {
                            rewritten[0]++;
                            super.visitMethodInsn(opcode, owner,
                                "getFrameworkAccess", descriptor, isInterface);
                            return;
                        }
                        super.visitMethodInsn(opcode, owner, name,
                            descriptor, isInterface);
                    }
                };
            }
        };
        reader.accept(visitor, 0);
        OutputStream out = new FileOutputStream(args[1]);
        try { out.write(writer.toByteArray()); } finally { out.close(); }
        System.out.println("TOUCHPOINT_COMPAT_PATCH=PASS calls=" + rewritten[0]);
    }
}
