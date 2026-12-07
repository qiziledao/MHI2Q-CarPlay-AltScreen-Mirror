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
 * Add the touchpoint lifecycle calls to the older CarPlayHook builds.
 *
 * The donated hook already calls the engine directly; the MMI Mirror / RGI
 * hooks predate it.  Prepend one guarded call to onActivate and onDeactivate.
 * The call is skipped when the hook already mentions TouchpadLifecycle, so
 * re-running the build is safe.
 */
public final class OldHookTouchpointPatch {
    private static final String LIFECYCLE =
        "com/luka/carplay/touchpoint/TouchpadLifecycle";
    private static final String ENGINE =
        "com/luka/carplay/touchpoint/TouchPointEngine";

    private OldHookTouchpointPatch() {}

    public static void main(String[] args) throws Exception {
        if (args.length != 2) {
            throw new IllegalArgumentException("usage: input.class output.class");
        }
        byte[] bytes = readAll(args[0]);
        final boolean[] already = new boolean[1];
        new ClassReader(bytes).accept(new ClassVisitor(Opcodes.ASM9) {
            public MethodVisitor visitMethod(int access, String name,
                                             String descriptor,
                                             String signature,
                                             String[] exceptions) {
                return new MethodVisitor(Opcodes.ASM9) {
                    public void visitMethodInsn(int opcode, String owner,
                                                String method, String desc,
                                                boolean isInterface) {
                        if (LIFECYCLE.equals(owner)) already[0] = true;
                        // The donated hook drives the engine itself.
                        if (ENGINE.equals(owner)) already[0] = true;
                    }
                };
            }
        }, 0);
        if (already[0]) {
            write(args[1], bytes);
            System.out.println("TOUCHPOINT_HOOK_PATCH=SKIP already_present");
            return;
        }

        final int[] patched = new int[1];
        ClassReader reader = new ClassReader(bytes);
        ClassWriter writer = new ClassWriter(reader, ClassWriter.COMPUTE_MAXS);
        ClassVisitor visitor = new ClassVisitor(Opcodes.ASM9, writer) {
            public MethodVisitor visitMethod(int access, String name,
                                             String descriptor,
                                             String signature,
                                             String[] exceptions) {
                MethodVisitor base = super.visitMethod(
                    access, name, descriptor, signature, exceptions);
                final String hook = "onActivate".equals(name)
                        && "(Ljava/lang/Object;)V".equals(descriptor) ? "onActivate"
                    : "onDeactivate".equals(name) && "()V".equals(descriptor)
                        ? "onDeactivate" : null;
                if (hook == null) return base;
                return new MethodVisitor(Opcodes.ASM9, base) {
                    public void visitCode() {
                        super.visitCode();
                        patched[0]++;
                        super.visitMethodInsn(Opcodes.INVOKESTATIC,
                            LIFECYCLE, hook, "()V", false);
                    }
                };
            }
        };
        reader.accept(visitor, 0);
        write(args[1], writer.toByteArray());
        System.out.println("TOUCHPOINT_HOOK_PATCH=PASS methods=" + patched[0]);
    }

    private static byte[] readAll(String path) throws Exception {
        InputStream in = new FileInputStream(path);
        try {
            byte[] buf = new byte[65536];
            java.io.ByteArrayOutputStream out = new java.io.ByteArrayOutputStream();
            int n;
            while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
            return out.toByteArray();
        } finally {
            in.close();
        }
    }

    private static void write(String path, byte[] bytes) throws Exception {
        OutputStream out = new FileOutputStream(path);
        try { out.write(bytes); } finally { out.close(); }
    }
}
